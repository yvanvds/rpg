class_name FakeAiProvider
extends AiProvider
## A runtime AI provider that answers with canned or scripted replies, for
## tests and offline play. It never calls a model.
##
## A reply is a Dictionary with these optional keys:
## - "text": the reply text (default "");
## - "delay_sec": how long the "model" takes (default 0; the reply still
##   arrives on a later frame, never synchronously);
## - "error": if set, the request fails with this message;
## - "stream": if true, and the request passed an on_partial callable, the
##   reply text is revealed through it a little at a time over "delay_sec",
##   the way a streaming provider would.
##
## Replies are taken in order from [member replies]; when that is empty,
## [member responder] is called if set, otherwise [member default_reply] is used.
## Replies with a schema go through the same JSON and schema checks as a real
## provider's.

var replies: Array[Dictionary] = []
## Optional: func(job: AiJob) -> Dictionary, to compute a reply from the request.
var responder := Callable()
var default_reply := {"text": "..."}
## Every job this provider started, in order, for assertions.
var received: Array[AiJob] = []


func _start_job(job: AiJob) -> AiResult:
	received.append(job)
	var reply: Dictionary
	if not replies.is_empty():
		reply = replies.pop_front()
	elif responder.is_valid():
		reply = responder.call(job)
	else:
		reply = default_reply
	job.data["reply"] = reply
	job.data["ready_msec"] = job.started_msec + int(float(reply.get("delay_sec", 0.0)) * 1000.0)
	job.data["started_frame"] = Engine.get_process_frames()
	job.data["streamed"] = 0
	return null


func _poll_job(job: AiJob) -> AiResult:
	if Engine.get_process_frames() == job.data["started_frame"]:
		return null
	var reply: Dictionary = job.data["reply"]
	var now := Time.get_ticks_msec()
	if reply.get("stream", false) and not reply.has("error"):
		_stream(job, str(reply.get("text", "")), now)
	if now < job.data["ready_msec"]:
		return null
	if reply.has("error"):
		return AiResult.failure(str(reply.error), str(reply.get("text", "")))
	return _result_from_reply(str(reply.get("text", "")), job.schema)


## Reveals the share of [param text] that matches the time elapsed.
func _stream(job: AiJob, text: String, now: int) -> void:
	var span := maxi(job.data["ready_msec"] - job.started_msec, 1)
	var shown := clampi(int(text.length() * float(now - job.started_msec) / span), 0, text.length())
	if shown > job.data["streamed"]:
		job.data["streamed"] = shown
		_emit_partial(job, text.left(shown))
