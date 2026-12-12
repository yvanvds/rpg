class_name AiJob
extends RefCounted
## One request travelling through an AiProvider: its inputs, its bookkeeping,
## and the signal the awaiting caller is suspended on.

## Emitted once, with the AiResult, when the job is done.
signal finished(result: AiResult)

var id := 0
var system_prompt := ""
var user_message := ""
## "fast" or "smart" (see AiProvider.TIER_FAST / TIER_SMART).
var tier := ""
## JSON Schema the reply must match; empty means "free text".
var schema := {}
var timeout_sec := 0.0
## Optional: func(text_so_far: String), called while the reply streams in
## (see AiProvider.request).
var on_partial := Callable()
## Time.get_ticks_msec() when the job left the queue and started running.
var started_msec := 0
## Provider-specific state (process id, thread, scripted reply, ...).
var data := {}
