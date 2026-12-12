extends GutTest
## Tests for the AiProvider request flow (queueing, timeouts, schema checks),
## driven through FakeAiProvider.

const SCHEMA := {
	"type": "object",
	"properties": {"answer": {"type": "integer"}},
	"required": ["answer"],
}

var _provider: FakeAiProvider


func before_each() -> void:
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)


## Starts a request without awaiting it; the returned box gets "result" when
## the request is done.
func _start(message := "hi", schema := {}, timeout_sec := 0.0) -> Dictionary:
	var box := {"result": null}
	var run := func() -> void:
		box.result = await _provider.request("system", message, AiProvider.TIER_FAST, schema, timeout_sec)
	run.call()
	return box


func test_successful_request() -> void:
	_provider.replies = [{"text": "Well met, traveller."}]
	var result: AiResult = await _provider.request("You are an innkeeper.", "Hello")
	assert_true(result.ok, str(result))
	assert_eq(result.text, "Well met, traveller.")
	assert_eq(result.error, "")
	assert_null(result.json)
	assert_eq(_provider.received[0].system_prompt, "You are an innkeeper.")
	assert_eq(_provider.received[0].user_message, "Hello")


func test_request_with_schema_returns_parsed_json() -> void:
	_provider.replies = [{"text": "{\"answer\": 5}"}]
	var result: AiResult = await _provider.request("s", "2+3?", AiProvider.TIER_FAST, SCHEMA)
	assert_true(result.ok, str(result))
	assert_eq(result.json, {"answer": 5.0})


func test_schema_mismatch_result() -> void:
	_provider.replies = [{"text": "{\"answer\": \"five\"}"}]
	var result: AiResult = await _provider.request("s", "2+3?", AiProvider.TIER_FAST, SCHEMA)
	assert_false(result.ok)
	assert_string_contains(result.error, "does not match the schema")
	assert_string_contains(result.error, "$.answer")
	assert_eq(result.text, "{\"answer\": \"five\"}", "the raw reply is kept for logging")
	assert_null(result.json)


func test_reply_that_is_not_json_fails_schema_request() -> void:
	_provider.replies = [{"text": "Sure! The answer is 5."}]
	var result: AiResult = await _provider.request("s", "2+3?", AiProvider.TIER_FAST, SCHEMA)
	assert_false(result.ok)
	assert_string_contains(result.error, "not valid JSON")


func test_timeout_result() -> void:
	_provider.replies = [{"text": "too late", "delay_sec": 5.0}]
	var result: AiResult = await _provider.request("s", "m", AiProvider.TIER_FAST, {}, 0.2)
	assert_false(result.ok)
	assert_string_contains(result.error, "timed out")
	assert_almost_eq(result.duration_sec, 0.2, 0.15)
	assert_eq(_provider.pending_count(), 0)


func test_default_timeout_applies() -> void:
	_provider.default_timeout_sec = 0.1
	_provider.replies = [{"delay_sec": 5.0}]
	var result: AiResult = await _provider.request("s", "m")
	assert_string_contains(result.error, "timed out after 0.1")


func test_scripted_error() -> void:
	_provider.replies = [{"error": "model overloaded"}]
	var result: AiResult = await _provider.request("s", "m")
	assert_false(result.ok)
	assert_eq(result.error, "model overloaded")


func test_unknown_tier_fails() -> void:
	var result: AiResult = await _provider.request("s", "m", "medium")
	assert_false(result.ok)
	assert_string_contains(result.error, "unknown model tier")


func test_two_concurrent_requests_both_complete() -> void:
	_provider.replies = [{"text": "one", "delay_sec": 0.3}, {"text": "two", "delay_sec": 0.3}]
	var start := Time.get_ticks_msec()
	var a := _start("first")
	var b := _start("second")
	await wait_until(func() -> bool: return a.result != null and b.result != null, 3.0)
	var elapsed := (Time.get_ticks_msec() - start) / 1000.0
	assert_true(a.result.ok and b.result.ok)
	assert_eq(a.result.text, "one")
	assert_eq(b.result.text, "two")
	assert_lt(elapsed, 0.55, "the two requests ran side by side, not one after the other")


func test_requests_beyond_the_cap_are_queued() -> void:
	_provider.max_concurrent = 2
	for i in 3:
		_provider.replies.append({"text": str(i), "delay_sec": 0.3})
	var boxes := [_start("0"), _start("1"), _start("2")]
	await wait_until(func() -> bool: return boxes.all(func(b: Dictionary) -> bool: return b.result != null), 3.0)
	var jobs := _provider.received
	assert_eq(jobs.size(), 3)
	assert_true(boxes.all(func(b: Dictionary) -> bool: return b.result.ok))
	assert_lt(jobs[1].started_msec - jobs[0].started_msec, 100, "first two start together")
	assert_gte(jobs[2].started_msec - jobs[0].started_msec, 250, "third waits for a free slot")


func test_reply_never_arrives_synchronously() -> void:
	var box := _start()
	assert_null(box.result, "the request returns to the caller before the reply")
	await wait_until(func() -> bool: return box.result != null, 1.0)
	assert_true(box.result.ok)


func test_freeing_the_provider_ends_pending_requests() -> void:
	_provider.replies = [{"delay_sec": 5.0}, {"delay_sec": 5.0}, {"delay_sec": 5.0}]
	var boxes := [_start(), _start(), _start()]
	await wait_process_frames(2)
	remove_child(_provider)
	await wait_process_frames(1)
	for b in boxes:
		assert_not_null(b.result)
		assert_string_contains(b.result.error, "shut down")


func test_streamed_reply_is_revealed_through_on_partial() -> void:
	_provider.replies = [{"text": "Well met, traveller of the long road.", "delay_sec": 0.4, "stream": true}]
	var partials: Array[String] = []
	var result: AiResult = await _provider.request("s", "m", AiProvider.TIER_FAST, {}, 0.0,
			func(text: String) -> void: partials.append(text))
	assert_true(result.ok, str(result))
	assert_gt(partials.size(), 3, "revealed a little at a time")
	for i in range(1, partials.size()):
		assert_true(partials[i].begins_with(partials[i - 1]) and partials[i].length() > partials[i - 1].length())
	assert_eq(partials[-1], result.text, "the whole text by the end")


func test_reply_is_not_streamed_unless_asked() -> void:
	_provider.replies = [{"text": "Hello there.", "delay_sec": 0.2}]
	var partials: Array[String] = []
	var result: AiResult = await _provider.request("s", "m", AiProvider.TIER_FAST, {}, 0.0,
			func(text: String) -> void: partials.append(text))
	assert_true(result.ok)
	assert_eq(partials, [] as Array[String])
