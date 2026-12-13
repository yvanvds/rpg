extends LlmTest
## End-to-end against the real `claude` CLI: AI-judged crafting at the
## village's bench (docs/DESIGN.md, "Crafting"). The player gathers
## materials from the pickups round the village, crafts two different
## inventions at the bench (a charm of glowmoss, owl feather and spider
## silk; a spear of flint, oak and reed), finds them in the pack with their
## base type's model and the AI's tint, then makes the first again from the
## recipe book, with no AI call. The two judgements are printed. Skipped in
## CI and when `claude` is missing (see tests/llm_test.gd). Uses the owner's
## quota: two smart-tier requests, up to four if an attempt fails.
##
## Run with a display (xvfb-run, not --headless) to also save screenshots to
## user://screenshots/crafting_*.png.

const SCENE := preload("res://scenes/world/village.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
## Real seconds to allow for a judgement.
const REPLY_TIMEOUT := 150.0
const PICKUPS: Array[String] = ["GlowmossFallenTree", "GlowmossClearing", "OwlFeatherCampfire", "OwlFeatherPath",
	"SpiderSilkWest", "SpiderSilkEast", "FlintRockslideWest", "OakBranchMill", "RiverReedSouth"]
## Each invention: the materials, the intent, a plainer intent to try if the
## first fails, and the base types that would fit.
const INVENTIONS := [
	{
		"materials": {"glowmoss": 1, "owl_feather": 1, "spider_silk": 1},
		"intent": "Bind the owl feather and a tuft of glowmoss together with spider silk, and hang it on a silk "
				+ "cord to wear round my neck as a charm that keeps curses and restless spirits away.",
		"again": "A simple protective charm on a cord: the feather and the moss tied together with the silk.",
		"types": ["amulet", "trinket"],
	},
	{
		"materials": {"flint": 1, "oak_branch": 1, "river_reed": 2},
		"intent": "Knap the flint into a sharp leaf-shaped point and lash it to the end of the oak branch "
				+ "with twisted river reed, to make a hunting spear.",
		"again": "A plain spear: a flint point tied onto an oak shaft with reed cord.",
		"types": ["spear"],
	},
]

var _village: Village
var _player: Player
var _panel: CraftingPanel
var _provider: AiProvider
var _clock: Node
var _saved_clock := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_clock.paused = true
	_clock.set_time(9.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_panel = _village.crafting_panel
	_provider = AiAutoload.create_provider(AiAutoload.PROVIDER_CLAUDE_CLI)
	add_child(_provider)
	_panel.provider = _provider
	_panel.timeout_sec = REPLY_TIMEOUT - 10.0
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")


func after_all() -> void:
	_panel.close()
	_village.recipe_book_screen.close()
	_village.inventory_screen.close()
	_clock.day = _saved_clock.day
	_clock.set_time(_saved_clock.hour)
	_clock.paused = _saved_clock.paused
	_village.free()
	_provider.free()


## Stands the player by [param target], facing it, and uses it.
func _use(target: Interactable, offset := Vector3(0.0, 0.0, 1.0)) -> void:
	_player.global_position = target.global_position + offset + Vector3.UP * 0.6
	_player.velocity = Vector3.ZERO
	_player.look_toward(-Vector3(offset.x, 0.0, offset.z).normalized())
	await wait_physics_frames(10)
	assert_eq(_player.current_interactable, target, "%s is offered" % target.name)
	_player.interact()


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# GUT's own window would cover the game.
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/crafting_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


func _craft(chosen: Dictionary, intent: String) -> CraftOutcome:
	_panel.clear_chosen()
	for id in chosen:
		_panel.set_chosen(id, chosen[id])
	_panel.set_intent(intent)
	clear_signal_watcher()
	watch_signals(_panel)
	_panel.get_craft_button().pressed.emit()
	await wait_process_frames(2)
	if _panel.is_working():
		await _shot("working")
	if get_signal_emit_count(_panel, "craft_finished") == 0:
		await wait_for_signal(_panel.craft_finished, REPLY_TIMEOUT, "the judgement")
	if get_signal_emit_count(_panel, "craft_finished") == 0:
		return CraftOutcome.new()
	var outcome: CraftOutcome = get_signal_parameters(_panel, "craft_finished")[0]
	gut.p("---- judgement (%.1f s) for \"%s\" ----\n%s\nengine: %s\n----" % [outcome.duration_sec, intent,
			JSON.stringify(outcome.reply, "  "), "; ".join(outcome.notes) if not outcome.notes.is_empty() else "kept as is"])
	return outcome


func test_gather_craft_two_inventions_and_make_one_again_from_the_recipe_book() -> void:
	# Gather.
	for pickup_name in PICKUPS:
		var pickup: MaterialPickup = _village.get_node("Mossbrook/Pickups/" + pickup_name)
		await _use(pickup)
		assert_eq(pickup.taken_day, _clock.day, "%s gathered" % pickup_name)
	for invention in INVENTIONS:
		for id in invention.materials:
			assert_gte(_player.inventory.count_of(id), invention.materials[id], "gathered enough %s" % id)

	# Craft two inventions at the bench.
	var bench: CraftingBench = _village.get_node("Mossbrook/Props/CraftingBench/Interactable")
	await _use(bench, bench.global_basis.z * 0.8)
	assert_true(_panel.is_open(), "the crafting panel opens")
	var made: Array[Item] = []
	for invention in INVENTIONS:
		var outcome := await _craft(invention.materials, invention.intent)
		if not outcome.success:
			gut.p("the first attempt failed (%s); trying a plainer intent" % outcome.flavour_text)
			outcome = await _craft(invention.materials, invention.again)
		assert_true(outcome.success, "made something from %s: %s" % [JSON.stringify(invention.materials), outcome])
		if not outcome.success:
			return
		assert_has(invention.types, outcome.item.base_type, "a fitting base type")
		assert_lte(_stat_total(outcome.item), float(outcome.budget), "within the power budget")
		assert_true(_panel.get_card().is_visible_in_tree(), "the item's card shows")
		assert_string_contains(_panel.get_result_text(), outcome.item.display_name)
		made.append(outcome.item)
		await _shot("result_%d" % made.size())
	var requests := _panel.get_crafter().requests_made
	assert_eq(_player.recipe_book.size(), 2, "two recipes")

	# Both in the pack, with their base type's model and icon and the AI's tint.
	_panel.close()
	assert_true(_village.inventory_screen.open())
	for item in made:
		var index := _player.inventory.stacks().find_custom(func(s: Dictionary) -> bool: return s.item.id == item.id)
		assert_gte(index, 0, "%s is in the pack" % item.display_name)
		var base_type: Dictionary = _world().get_base_type(item.base_type)
		assert_eq(ItemVisuals.mesh_path(item, _world()), base_type.mesh, "%s has the %s model" % [item.display_name,
				item.base_type])
		var icon := _village.inventory_screen.get_slot_icon(index)
		assert_eq(icon.texture.resource_path, base_type.icon)
		assert_eq((icon.material as ShaderMaterial).get_shader_parameter(&"tint"), item.tint, "in its tint")
		_village.inventory_screen.select(index)
	await _shot("inventory")
	_village.inventory_screen.close()

	# Make the first again, from the recipe book at the bench: no AI call.
	await _use(bench, bench.global_basis.z * 0.8)
	assert_true(_panel.open_recipe_book(), "the recipe book opens from the bench")
	await _shot("recipe_book")
	assert_true(_village.recipe_book_screen.select_recipe(made[0].id))
	var make := _village.recipe_book_screen.get_make_button()
	assert_not_null(make)
	if make == null:
		return
	assert_false(make.disabled, "the materials are still in the pack")
	var before := _player.inventory.count_of(made[0].id)
	make.pressed.emit()
	assert_eq(_player.inventory.count_of(made[0].id), before + 1, "another %s" % made[0].display_name)
	assert_eq(_panel.get_crafter().requests_made, requests, "with no AI call")
	await _shot("made_again")
	_panel.close()


static func _stat_total(item: Item) -> float:
	var total := 0.0
	for key in item.stats:
		total += float(item.stats[key])
	return total


func _world() -> Node:
	return get_tree().root.get_node("WorldData")
