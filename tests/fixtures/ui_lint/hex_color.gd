extends Label
## Lint fixture (tests/test_ui_lint.gd): a hex colour. Must fail.


func _ready() -> void:
	add_theme_color_override("font_color", "#ff0000")
