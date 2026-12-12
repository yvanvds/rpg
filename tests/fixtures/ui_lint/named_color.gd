extends Label
## Lint fixture (tests/test_ui_lint.gd): a named engine colour. Must fail.


func _ready() -> void:
	self_modulate = Color.RED
