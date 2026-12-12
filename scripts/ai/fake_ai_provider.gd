class_name FakeAiProvider
extends AiProvider
## A runtime AI provider that answers with canned or scripted replies, for
## tests and offline play. It never calls a model.
##
## A reply is a Dictionary with these optional keys:
## - "text": the reply text (default "");
## - "delay_sec": how long the "model" takes (default 0; the reply still
##   arrives on a later frame, never synchronously);
## - "error": if set, the request fails with this message.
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
	return null


func _poll_job(job: AiJob) -> AiResult:
	if Engine.get_process_frames() == job.data["started_frame"]:
		return null
	if Time.get_ticks_msec() < job.data["ready_msec"]:
		return null
	var reply: Dictionary = job.data["reply"]
	if reply.has("error"):
		return AiResult.failure(str(reply.error), str(reply.get("text", "")))
	return _result_from_reply(str(reply.get("text", "")), job.schema)
