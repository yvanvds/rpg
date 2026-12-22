class_name AiProvider
extends Node
## Base class for runtime AI providers (see docs/design/runtime-ai.md, "Runtime
## AI providers").
##
## Usage, from any node:
## [codeblock]
## var result: AiResult = await AI.request(system_prompt, message, AiProvider.TIER_FAST, schema)
## if result.ok:
##     use(result.json)
## [/codeblock]
##
## [method request] never blocks the main thread: it queues a job and returns
## (to the awaiting caller) when the job is done. Jobs are driven from
## [method _process], at most [member max_concurrent] at a time; the rest wait
## in a FIFO queue. The provider keeps running while the scene tree is paused,
## since the world may pause around a conversation.
##
## [b]Streaming.[/b] A request may pass an [code]on_partial[/code] callable,
## [code]func(text_so_far: String)[/code]: a provider that can stream calls it
## on the main thread, while the request is still running, with the reply so
## far (for a request with a schema, the JSON text so far, which is not
## valid JSON until it is complete). A provider that cannot stream never
## calls it, so a caller must not depend on it. The final result still comes
## back from [method request], checked as usual.
##
## A subclass implements [method _start_job], [method _poll_job] and
## [method _cancel_job]. This base class does the queueing, the timeouts and
## the schema checks.

## Background NPC decisions: cheap and quick.
const TIER_FAST := "fast"
## Dialogue: a stronger model.
const TIER_SMART := "smart"
const TIERS := [TIER_FAST, TIER_SMART]

const DEFAULT_TIMEOUT_SEC := 60.0
const DEFAULT_MAX_CONCURRENT := 2

## How many jobs may run at once; the rest are queued.
var max_concurrent := DEFAULT_MAX_CONCURRENT
## Used when a request passes a timeout of 0 or less.
var default_timeout_sec := DEFAULT_TIMEOUT_SEC

var _next_id := 1
var _queue: Array[AiJob] = []
var _running: Array[AiJob] = []


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Sends one request and returns its AiResult once it is done. Must be awaited.
##
## [param tier] is [constant TIER_FAST] or [constant TIER_SMART].
## [param schema] is a JSON Schema the reply must match; when it is empty the
## reply is free text. [param timeout_sec] counts from when the request starts
## running (not while it is queued); 0 or less means [member default_timeout_sec].
## [param on_partial], when valid, receives the reply so far while it streams
## (see the class description).
func request(system_prompt: String, user_message: String, tier := TIER_FAST,
		schema := {}, timeout_sec := 0.0, on_partial := Callable()) -> AiResult:
	var job := AiJob.new()
	job.id = _next_id
	_next_id += 1
	job.system_prompt = system_prompt
	job.user_message = user_message
	job.tier = tier
	job.schema = schema
	job.timeout_sec = timeout_sec if timeout_sec > 0.0 else default_timeout_sec
	job.on_partial = on_partial
	_queue.append(job)
	# The job's signal is only ever emitted deferred, so this await is always
	# reached first.
	var result: AiResult = await job.finished
	return result


## Number of jobs queued or running.
func pending_count() -> int:
	return _queue.size() + _running.size()


func _process(_delta: float) -> void:
	while _running.size() < max_concurrent and not _queue.is_empty():
		var job: AiJob = _queue.pop_front()
		job.started_msec = Time.get_ticks_msec()
		_running.append(job)
		if not TIERS.has(job.tier):
			_finish(job, AiResult.failure("unknown model tier \"%s\"" % job.tier))
			continue
		var early := _start_job(job)
		if early != null:
			_finish(job, early)

	for job in _running.duplicate():
		var result := _poll_job(job)
		if result == null and _elapsed_sec(job) > job.timeout_sec:
			_cancel_job(job)
			result = AiResult.failure("timed out after %.1f s" % job.timeout_sec)
		if result != null:
			_finish(job, result)


func _exit_tree() -> void:
	for job in _running.duplicate():
		_cancel_job(job)
		_finish(job, AiResult.failure("AI provider was shut down"))
	for job in _queue.duplicate():
		_queue.erase(job)
		_emit_finished(job, AiResult.failure("AI provider was shut down"))


## Starts a job. Return an AiResult to finish it immediately (for example when
## it cannot be started), or null when it is now running.
func _start_job(_job: AiJob) -> AiResult:
	return AiResult.failure("%s does not implement _start_job" % get_script().resource_path)


## Called every frame for a running job. Return its AiResult when it is done,
## or null while it is still running. Use [method _result_from_reply] to turn
## the model's reply into a result.
func _poll_job(_job: AiJob) -> AiResult:
	return null


## Abandon a running job (timeout or shutdown): stop its work and free what it
## holds. Its result is reported by the caller.
func _cancel_job(_job: AiJob) -> void:
	pass


## Builds the result for a reply. Without a schema any text is a success; with
## one, the text (or [param parsed], if the provider already parsed it) must be
## JSON that matches the schema.
static func _result_from_reply(reply_text: String, schema: Dictionary,
		parsed: Variant = null) -> AiResult:
	if schema.is_empty():
		return AiResult.success(reply_text)
	var value: Variant = parsed
	if value == null:
		var json := JSON.new()
		if json.parse(reply_text) != OK:
			return AiResult.failure("reply is not valid JSON: %s" % json.get_error_message(), reply_text)
		value = json.data
	var mismatch := JsonSchemaLite.validate(value, schema)
	if mismatch != "":
		return AiResult.failure("reply does not match the schema: %s" % mismatch, reply_text)
	return AiResult.success(reply_text, value)


## Passes the reply so far to the job's on_partial callable, if it has one.
## Call it from [method _poll_job] (the main thread).
func _emit_partial(job: AiJob, text_so_far: String) -> void:
	if job.on_partial.is_valid():
		job.on_partial.call(text_so_far)


func _elapsed_sec(job: AiJob) -> float:
	return (Time.get_ticks_msec() - job.started_msec) / 1000.0


func _finish(job: AiJob, result: AiResult) -> void:
	_running.erase(job)
	result.duration_sec = _elapsed_sec(job)
	_emit_finished(job, result)


## Deferred, so the awaiting caller resumes outside this provider's own
## callbacks (it may free the provider) and never before it awaits.
func _emit_finished(job: AiJob, result: AiResult) -> void:
	job.finished.emit.call_deferred(result)
