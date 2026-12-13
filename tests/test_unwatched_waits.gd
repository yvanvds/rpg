extends GutTest
## UnwatchedWaits: waits that keep their object out of GUT's signal watcher (#54).

signal fired(a: int, b: String)


class Emitter:
	extends Node
	signal done(value: int)


func test_next_emit_returns_the_first_emit_s_arguments() -> void:
	var emits := UnwatchedWaits.record_next(fired)
	(func() -> void:
		fired.emit(1, "one")
		fired.emit(2, "two")).call_deferred()
	var args: Variant = await UnwatchedWaits.next_emit(self, emits, 1.0, "the emit")
	assert_eq(args, [1, "one"])


func test_next_emit_is_null_when_the_signal_never_fires() -> void:
	var emits := UnwatchedWaits.record_next(fired)
	assert_null(await UnwatchedWaits.next_emit(self, emits, 0.1))


func test_waiting_on_a_node_s_signal_does_not_watch_the_node() -> void:
	var emitter := Emitter.new()
	add_child(emitter)
	var emits := UnwatchedWaits.record_next(emitter.done)
	emitter.done.emit.call_deferred(7)
	assert_eq(await UnwatchedWaits.next_emit(self, emits, 1.0), [7])
	assert_false(_signal_watcher.is_watching_object(emitter), "the node is not in GUT's signal watcher")
	emitter.free()


func test_navigation_waits_for_the_bake_without_watching_the_village() -> void:
	var village := Village.new()
	(func() -> void: village._navigation_ready = true).call_deferred()
	assert_true(await UnwatchedWaits.navigation(self, village, 1.0))
	assert_false(_signal_watcher.is_watching_object(village), "the village is not in GUT's signal watcher")
	village.free()


func test_navigation_is_false_when_the_bake_does_not_finish_in_time() -> void:
	var village := Village.new()
	assert_false(await UnwatchedWaits.navigation(self, village, 0.1))
	village.free()
