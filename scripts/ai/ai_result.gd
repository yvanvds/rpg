class_name AiResult
extends RefCounted
## The outcome of one runtime AI request (see AiProvider.request).
##
## A failed request never raises: it comes back with [member ok] false and a
## readable [member error]. Callers must check [member ok] before using
## [member text] or [member json].

## True when the provider answered and, if a schema was given, the reply
## parsed as JSON and matched it.
var ok := false
## The model's reply text. May be filled even when [member ok] is false (for
## example on a schema mismatch), for logging.
var text := ""
## The parsed reply when the request had a JSON Schema and [member ok] is true;
## null otherwise.
var json: Variant = null
## A readable reason when [member ok] is false; "" otherwise.
var error := ""
## Seconds from the moment the request started running (after any queueing)
## until it finished.
var duration_sec := 0.0


static func success(reply_text: String, parsed: Variant = null) -> AiResult:
	var r := AiResult.new()
	r.ok = true
	r.text = reply_text
	r.json = parsed
	return r


static func failure(message: String, reply_text := "") -> AiResult:
	var r := AiResult.new()
	r.ok = false
	r.error = message
	r.text = reply_text
	return r


func _to_string() -> String:
	if ok:
		return "AiResult(ok, %.2fs, %s)" % [duration_sec, text.left(80)]
	return "AiResult(error, %.2fs, %s)" % [duration_sec, error]
