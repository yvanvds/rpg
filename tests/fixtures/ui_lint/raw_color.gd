extends Label
## Lint fixture (tests/test_ui_lint.gd): a raw Color literal. Must fail.


func _ready() -> void:
	modulate = Color(1, 0, 0)
