extends GutTest
## The player's HUD (scenes/ui/hud.tscn): the world prompt, and toasts for
## messages, what goes into a watched inventory and a watched quest log.

const HUD_SCENE := preload("res://scenes/ui/hud.tscn")

var _hud: Hud
var _world: Node
var _saved_motion: Variant


func before_each() -> void:
	_saved_motion = ProjectSettings.get_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	_world = get_tree().root.get_node("WorldData")
	_hud = HUD_SCENE.instantiate()
	add_child_autofree(_hud)


func after_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, _saved_motion)


func test_the_prompt_shows_a_keyhint_and_the_name_under_it() -> void:
	assert_false(_hud.is_prompt_visible(), "hidden at first")
	_hud.show_prompt("E", "Talk", "Marta Hollyhock")
	assert_true(_hud.is_prompt_visible())
	assert_eq(_hud.prompt_hint.keys, PackedStringArray(["E"]))
	assert_eq(_hud.prompt_hint.action, "Talk")
	assert_eq(_hud.prompt_name.text, "Marta Hollyhock")
	assert_eq(_hud.prompt_name.theme_type_variation, UiTokens.TYPE_PROMPT_NAME)
	_hud.show_prompt("E", "Use")
	assert_false(_hud.prompt_name.visible, "no name line without a name")
	_hud.hide_prompt()
	assert_false(_hud.is_prompt_visible())


func test_toasts_sit_above_the_windows() -> void:
	var layer := _hud.toasts.get_parent() as CanvasLayer
	assert_gt(layer.layer, 11, "above the screens' canvas layers")
	assert_true(_hud.layer < layer.layer, "the prompt stays under them")


func test_a_message_is_a_toast() -> void:
	var card := _hud.toast("Saving is off", "No game session", "Start the game from the main menu.", BvToasts.KIND_WARNING)
	assert_eq(Hud.toast_text(card), {"eyebrow": "Saving is off", "title": "No game session",
			"body": "Start the game from the main menu."})
	assert_eq(_hud.last_toast(), Hud.toast_text(card))


func test_what_somebody_calls_out_is_a_caption_for_a_while() -> void:
	assert_false(_hud.caption.visible)
	var short := _hud.say("The Burning Bush", "Mortal!")
	assert_eq(short, Hud.CAPTION_LEAST)
	assert_gt(_hud.say("The Burning Bush", "I am in the middle of a sentence, and it is a long one, so you will wait."), short)
	assert_true(_hud.caption.visible)
	assert_eq(_hud.caption_name.text, "The Burning Bush")
	await wait_seconds(short + 0.2)
	assert_true(_hud.caption.visible, "the first one's time doesn't take the second away")
	_hud.hush()
	assert_false(_hud.caption.visible)


func test_what_goes_into_a_watched_inventory_is_toasted_once() -> void:
	var pack := Inventory.new()
	_hud.watch_inventory(pack)
	var stew := Item.from_data(_world, "glowcap_stew")
	pack.add(stew, 2)
	assert_eq(_hud.toasts.get_toasts().size(), 1)
	assert_eq(_hud.last_toast(), {"eyebrow": Hud.ITEM_ACQUIRED, "title": stew.display_name, "body": "× 2"})
	pack.add(stew, 1, false)
	pack.load_dict(pack.to_dict())
	assert_eq(_hud.toasts.get_toasts().size(), 1, "a quiet add and a load are not toasted")
	_hud.watch_inventory(Inventory.new())
	pack.add(stew)
	assert_eq(_hud.toasts.get_toasts().size(), 1, "an inventory no longer watched is not")


func test_a_quest_log_s_changes_are_toasted() -> void:
	var log := QuestLog.new()
	_hud.watch_quests(log)
	var quest := Quest.new()
	quest.title = "Glowcaps for the stew"
	quest.objectives.append({"type": "visit", "place_id": "forest_edge", "done": true})
	log.quest_offered.emit(quest)
	assert_eq(_hud.toasts.get_toasts().size(), 0, "an offer is not")
	log.quest_accepted.emit(quest)
	assert_eq(_hud.last_toast().eyebrow, Hud.QUEST_ACCEPTED)
	log.objective_done.emit(quest, 0)
	assert_eq(_hud.last_toast(), {"eyebrow": Hud.QUEST_UPDATED, "title": quest.title, "body": "Done: Go to the forest edge"})
	log.quest_completed.emit(quest)
	assert_eq(_hud.last_toast(), {"eyebrow": Hud.QUEST_COMPLETED, "title": quest.title, "body": ""})
