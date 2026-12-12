extends RefCounted
## Sends key presses through a viewport, as the player's keyboard would:
## the focused control gets them, then the nodes' input handlers. For the
## UI component tests.


## Presses and releases [param keycode] (with [param shift] held) in
## [param viewport].
static func press(viewport: Viewport, keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.shift_pressed = shift
		event.pressed = pressed
		viewport.push_input(event)
