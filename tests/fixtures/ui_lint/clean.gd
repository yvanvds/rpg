extends Label
## Lint fixture (tests/test_ui_lint.gd): token colours only, and a comment
## that mentions Color(1, 0, 0) and #ff0000. Must pass.


func _ready() -> void:
	self_modulate = UiTokens.ACCENT_TEXT  # not Color(1, 0, 0)
	text = "Room #12"
