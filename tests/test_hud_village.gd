extends GutTest
## End-to-end: the player's HUD in the village (scenes/world/village.tscn,
## FakeAiProvider; docs/DESIGN.md, "UI").
##
## - Standing at an NPC, the bench or a pickup shows exactly one world prompt
##   keyhint, key E, verb "Talk", "Use" or "Gather", and the target's name.
## - Gathering adds one "Item acquired" toast, the name in its rarity's
##   colour with the item's icon; a quest being accepted, moved on and
##   turned in adds quest toasts; show_message is a toast, and there is no
##   message label.
## - NPC nameplates use the display font (Cinzel) with the role under it.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/hud_*.png.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/hud_village"
const TIMEOUT := 30.0
const MARTA_QUEST := {
	"title": "Glowcaps for the stew",
	"description": "Fetch a glowcap from the standing stones for my harvest stew.",
	"objectives": [
		{"type": "visit", "place_id": "forest_edge"},
	],
	"reward": {"item_id": "glowcap_stew", "count": 2},
}

var _village: Village
var _player: Player
var _hud: Hud
var _spawner: NpcSpawner
var _fake: FakeAiProvider
var _clock: Node
var _saves: Node
var _saved := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saves = get_tree().root.get_node("SaveSystem")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day, "root": _saves.root_dir}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_hud = _player.hud
	_spawner = _village.get_node("Npcs")
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village.conversation.provider = _fake
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, TIMEOUT, "navigation mesh baked")


func after_all() -> void:
	_village.conversation.close()
	_village.free()
	_fake.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_village.conversation.close()
	_player.inventory.clear()
	_village.quest_log.clear()
	for toast in _hud.toasts.get_toasts():
		_hud.toasts.dismiss(toast)
	await wait_process_frames(1)


## Puts the player [param distance] metres from [param target], facing it,
## and lets the HUD catch up.
func _stand_at(target: Node3D, distance := 1.0, side := Vector3.BACK) -> void:
	_player.global_position = target.global_position + side * distance + Vector3.UP * 0.3
	_player.velocity = Vector3.ZERO
	_player.look_toward(-side)
	await wait_physics_frames(3)


## The visible keyhints in the HUD.
func _keyhints() -> Array:
	return _hud.find_children("*", "", true, false).filter(
			func(n: Node) -> bool: return n is BvKeyhint and n.is_visible_in_tree())


func _assert_prompt(verb: String, target: String) -> void:
	var hints := _keyhints()
	assert_eq(hints.size(), 1, "exactly one keyhint")
	if hints.size() != 1:
		return
	var hint: BvKeyhint = hints[0]
	assert_eq(hint.get_keycaps().map(func(k: BvKeycap) -> String: return k.key), ["E"], "one key, E")
	assert_eq(hint.action, verb)
	assert_eq(_hud.prompt_name.text, target)
	assert_true(_hud.prompt_name.visible)
	var screen := _hud.world_prompt.get_viewport_rect().size
	var rect := _hud.world_prompt.get_global_rect()
	assert_almost_eq(rect.get_center().x, screen.x / 2.0, 1.0, "centred")
	assert_gt(rect.position.y, screen.y / 2.0, "below the middle of the screen")


func _toasts_with(eyebrow: String) -> Array:
	return _hud.toasts.get_toasts().filter(
			func(t: PanelContainer) -> bool: return Hud.toast_text(t).eyebrow == eyebrow)


func test_at_an_npc_the_prompt_is_talk() -> void:
	var marta := _spawner.get_npc("marta")
	marta.start_talk(_player)  # She holds still.
	await _stand_at(marta, 1.2)
	assert_eq(_player.current_interactable, marta.interactable)
	_assert_prompt("Talk", "Marta Hollyhock")
	await _shot("npc_prompt")
	marta.end_talk()


func test_at_the_bench_the_prompt_is_use() -> void:
	var bench: Interactable = _village.get_node("Mossbrook/Props/CraftingBench/Interactable")
	var side: Vector3 = (bench.global_basis.z * Vector3(1, 0, 1)).normalized()
	await _stand_at(bench, 0.6, side)
	assert_eq(_player.current_interactable, bench)
	_assert_prompt("Use", "Crafting bench")


func test_at_a_pickup_the_prompt_is_gather_and_gathering_toasts_the_item() -> void:
	var pickup: MaterialPickup = _village.get_node("Mossbrook").find_child("GlowcapStones1", true, false)
	pickup.taken_day = 0
	pickup.refresh()
	await _stand_at(pickup, 0.8)
	assert_eq(_player.current_interactable, pickup)
	_assert_prompt("Gather", "Glowcap")

	_player.interact()
	assert_eq(_hud.toasts.get_toasts().size(), 1, "one toast")
	var acquired := _toasts_with(Hud.ITEM_ACQUIRED)
	assert_eq(acquired.size(), 1, "an Item acquired toast")
	if acquired.size() != 1:
		return
	var toast: PanelContainer = acquired[0]
	assert_eq(Hud.toast_text(toast), {"eyebrow": Hud.ITEM_ACQUIRED, "title": "Glowcap", "body": ""})
	assert_eq(ItemRarity.of(pickup.item), ItemRarity.UNCOMMON, "a glowcap is tier 2")
	var title: Label = toast.get_node("Row/Text/Title")
	assert_eq(title.get_theme_color(&"font_color"), UiTokens.RARITY_UNCOMMON, "the name is in its rarity's colour")
	var icon: TextureRect = toast.get_node("Row/Icon")
	assert_true(icon.visible, "with the item's icon")
	assert_eq(icon.texture.resource_path, "res://assets/mossbrook_items/icons/mushroom.png")
	assert_eq((icon.material as ShaderMaterial).get_shader_parameter(&"tint"), pickup.item.tint, "tinted")
	await wait_physics_frames(2)
	assert_false(_hud.is_prompt_visible(), "the pickup is gone, and its prompt")
	await _shot("gathered")


func test_a_quest_moving_on_toasts_it() -> void:
	var log := _village.quest_log
	var quest := log.offer("marta", MARTA_QUEST)
	assert_not_null(quest, log.check_offer("marta", MARTA_QUEST))
	assert_eq(_hud.toasts.get_toasts().size(), 0, "an offer is not toasted")
	log.accept(quest.id)
	assert_eq(_hud.last_toast(), {"eyebrow": Hud.QUEST_ACCEPTED, "title": "Glowcaps for the stew", "body": ""})
	_player.global_position = _village.get_place_position("forest_edge") + Vector3(2.0, 1.0, 0.0)
	_player.velocity = Vector3.ZERO
	await wait_seconds(0.6)
	assert_eq(_hud.last_toast(), {"eyebrow": Hud.QUEST_UPDATED, "title": "Glowcaps for the stew",
			"body": "Done: Go to the forest edge"})
	assert_not_null(log.complete("marta", quest.id))
	assert_eq(_hud.last_toast(), {"eyebrow": Hud.QUEST_COMPLETED, "title": "Glowcaps for the stew", "body": ""})
	assert_eq(_toasts_with(Hud.ITEM_ACQUIRED).size(), 1, "and the reward is toasted")


func test_show_message_is_a_toast_and_there_is_no_message_label() -> void:
	_player.show_message("Game saved", "Day 1, 08:00")
	assert_eq(_hud.last_toast(), {"eyebrow": "Game saved", "title": "Day 1, 08:00", "body": ""})
	var labels := _player.find_children("*", "Label", true, false).filter(
			func(l: Label) -> bool: return l.name in ["Message", "InteractPrompt"])
	assert_eq(labels, [], "no legacy labels")
	assert_false(_hud.find_children("*", "", true, false).any(func(n: Node) -> bool: return n is BvWindow),
			"the HUD has no Window frames")


func test_npc_nameplates_use_the_display_font_and_show_the_role() -> void:
	for npc in _spawner.get_npcs():
		var plate := npc.nameplate
		assert_eq(plate.name_label.text, npc.display_name())
		assert_string_contains((plate.name_label.font as FontVariation).base_font.resource_path, "Cinzel",
				"%s's name is in Cinzel" % npc.npc_id)
		assert_eq(plate.name_label.modulate, UiTokens.ACCENT_TEXT)
		assert_gt(plate.name_label.outline_size, 0, "with an outline")
		assert_string_contains((plate.role_label.font as FontVariation).base_font.resource_path, "Italic",
				"the role in the flavour style")
		assert_true(plate.role_label.visible)
		assert_false(plate.role_label.text.is_empty())
	var marta := _spawner.get_npc("marta")
	assert_eq(marta.nameplate.role_label.text, "Tavern keeper and council member")
	marta.start_talk(_player)
	await _stand_at(marta, 3.0)
	assert_true(marta.nameplate.visible, "within 10 m")
	await _shot("nameplate")
	marta.end_talk()


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/hud_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
