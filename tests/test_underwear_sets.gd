extends GutTest
## The sets of underwear a new character can choose from (UnderwearSets, data/characters/underwear.json;
## docs/design/gear.md, "Underwear"; #300): two items that can be mixed with those of other sets, for everybody.

const WorldDataScript := preload("res://scripts/world/world_data.gd")

var _world: WorldDataScript


func before_all() -> void:
	_world = WorldDataScript.new()
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


func after_all() -> void:
	_world.free()


func test_every_set_is_a_top_and_a_bottom_that_exist() -> void:
	assert_gte(UnderwearSets.all().size(), 5)
	var ids := {}
	for entry: Dictionary in UnderwearSets.all():
		ids[entry.id] = true
		assert_ne(entry.name.strip_edges(), "", entry.id)
		var items := UnderwearSets.items(entry.id, _world)
		assert_eq(items.keys(), GearPiece.UNDER_SLOTS, entry.id)
		for slot: String in items:
			assert_eq(ItemVisuals.slot_of(items[slot], _world), slot, "%s: %s" % [entry.id, items[slot].id])
			assert_ne(items[slot].description, "", items[slot].id)
	assert_eq(ids.size(), UnderwearSets.all().size(), "each id once")
	assert_eq(UnderwearSets.items(UnderwearSets.all()[0].id, _world).values().map(func(item: Item) -> String: return item.id),
			Equipment.UNDERWEAR.values(), "the first is the plain set")


func test_each_race_begins_with_one_set_and_no_set_is_kept_from_anybody() -> void:
	var races := CharacterRaces.get_default().playable_ids()
	for race: String in races:
		var usual := UnderwearSets.all().filter(func(entry: Dictionary) -> bool: return race in entry.usual_for)
		assert_eq(usual.size(), 1, race)
		assert_eq(UnderwearSets.usual(race), usual[0].id, race)
	for entry: Dictionary in UnderwearSets.all():
		for race: String in entry.usual_for:
			assert_has(races, race, entry.id)
		assert_eq(entry.keys(), ["id", "name", "top", "bottom", "usual_for"], "nothing says who may wear it")
	assert_eq(UnderwearSets.usual("dryad"), UnderwearSets.all()[0].id, "an unknown race begins with the plain set")


func test_a_dye_colours_the_cloth_and_not_the_cords_or_clasps() -> void:
	for dye: Dictionary in UnderwearSets.colours():
		assert_true(Color.html_is_valid(dye.colour), dye.name)
	var dye := Color.html("#4d6a8a")
	var plain := UnderwearSets.items("silk", _world)
	var dyed := UnderwearSets.items("silk", _world, dye)
	for slot: String in dyed:
		assert_eq(dyed[slot].gear_tints().primary, dye)
		assert_lt(dyed[slot].gear_tints().secondary.get_luminance(), dye.get_luminance(), "the second colour is darker")
		assert_eq(dyed[slot].gear_tints().trim, plain[slot].gear_tints().trim, "the brass stays brass")
		assert_ne(plain[slot].gear_tints().primary, dye, "the item itself keeps its colours")
	assert_eq(UnderwearSets.items("tin", _world), {}, "there is no such set")


func test_clothes_of_every_cloth_get_wet_and_dry() -> void:
	for finish: String in GearPiece.FINISHES:
		assert_true(ResourceLoader.exists(GearPiece.FINISHES[finish]), finish)
		assert_has(CharacterWetness.MATERIALS, GearPiece.FINISH_MATERIALS[finish], finish)
	var wool := GearPiece.find("wool_shirt")
	var silk := GearPiece.find("silk_camisole")
	assert_eq([wool.material, silk.material], [&"wool", &"silk"])
	assert_gt(CharacterWetness.MATERIALS[wool.material].dries, CharacterWetness.MATERIALS[silk.material].dries,
			"wool stays wet longer than silk")
	var look: ShaderMaterial = silk.get_mesh().surface_get_material(0)
	assert_eq(look.get_shader_parameter(&"soaks"), Vector4(1.0, 1.0, 0.0, 1.0), "the clasps don't soak")
	# What is drawn without an alpha can't be seen through, wet or dry.
	var alpha := RegEx.create_from_string("\\bALPHA\\b")
	for path: String in [look.shader.resource_path, "res://scenes/characters/painterly_gear.gdshaderinc",
			"res://scenes/characters/painterly.gdshaderinc", "res://scenes/characters/wet.gdshaderinc"]:
		assert_null(alpha.search(FileAccess.get_file_as_string(path)), "%s: opaque" % path)
