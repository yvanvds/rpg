class_name UnwatchedWaits
extends RefCounted
## Waits for tests that keep the awaited object out of GUT's signal watcher.
##
## GutTest.wait_for_signal() (like watch_signals()) puts the signal's object
## in GUT's signal watcher. When the test then frees that object (a village it
## throws away and builds again, say), the watcher's clear after the test can
## hang for good going over it (#54). These poll with GutTest.wait_until()
## instead, which watches nothing.
##
## Use them for every village's navigation_ready, and for any signal of an
## object the test may free before it ends.
##
## The file name has no "test_" prefix, so GUT does not run it as a test.


## Waits until [param village] has baked its navigation mesh. True if it has,
## false if [param timeout] seconds went by first.
static func navigation(test: GutTest, village: Village, timeout: float) -> bool:
	if village.is_navigation_ready():
		return true
	return await test.wait_until(func() -> bool: return is_instance_valid(village) and village.is_navigation_ready(),
			timeout, "navigation mesh baked")


## Starts recording the next emit of [param sig], without watching its object.
## Call it before whatever makes the signal fire, then pass the result to
## [method next_emit].
static func record_next(sig: Signal) -> Array:
	var emits: Array = []
	sig.connect(func(...args: Array) -> void: emits.append(args), CONNECT_ONE_SHOT)
	return emits


## Waits until the signal [param emits] (from [method record_next]) records has
## fired. Returns its arguments, or null if [param timeout] seconds went by
## first.
static func next_emit(test: GutTest, emits: Array, timeout: float, msg := "") -> Variant:
	if not await test.wait_until(func() -> bool: return not emits.is_empty(), timeout, msg):
		return null
	return emits[0]
