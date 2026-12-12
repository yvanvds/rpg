extends GutTest
## The item data (data/items/), the Item class and how items look
## (ItemVisuals, the models in res://assets/mossbrook_items/ and their
## icons): docs/DESIGN.md, "Items".

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const ITEMS_DIR := "res://assets/mossbrook_items/"
const BASE_TYPE_IDS: Array[String] = ["blade", "spear", "hammer", "gauntlet", "goggles", "amulet",
	"potion", "gadget", "tool", "trinket", "food"]

var _world: WorldDataScript


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


## The entries of a list in a data file, as written (duplicates included).
func _raw(file: String, key: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/items/" + file))[key]


func test_the_item_data_loads_and_validates() -> void:
	assert_eq(_world.errors, PackedStringArray())
	assert_eq(_world.base_types.keys(), BASE_TYPE_IDS, "the fixed list of base types")
	assert_between(_world.materials.size(), 10, 15, "10 to 15 materials")
	assert_eq(_world.base_types.size(), _raw("base_types.json", "base_types").size(), "base type ids are unique")
	assert_eq(_world.materials.size() + _world.items.size(),
			_raw("materials.json", "materials").size() + _raw("items.json", "items").size(),
			"material and item ids are unique, across both files")


func test_base_types_have_a_mesh_an_icon_a_usage_and_stats() -> void:
	for base_type in _world.base_types.values():
		var what := "base type %s" % base_type.id
		assert_true(ResourceLoader.exists(base_type.mesh), "%s: mesh %s exists" % [what, base_type.mesh])
		assert_true(ResourceLoader.exists(base_type.icon), "%s: icon %s exists" % [what, base_type.icon])
		assert_true(ResourceLoader.exists(WorldDataScript.icon_mask_path(base_type.icon)), "%s: icon mask exists" % what)
		assert_has(_world.usages, base_type.usage, what)
		assert_gt(base_type.stats.size(), 0, "%s has stat keys" % what)
		for key in base_type.stats:
			assert_has(_world.stats, key, what)


func test_materials_have_a_tier_properties_a_mesh_and_an_icon() -> void:
	for material in _world.materials.values():
		var what := "material %s" % material.id
		assert_between(int(material.tier), 1, WorldDataScript.MAX_TIER, "%s: tier in range" % what)
		assert_gt(material.properties.size(), 0, "%s has properties" % what)
		for property in material.properties:
			assert_has(_world.properties, property, what)
		assert_true(ResourceLoader.exists(material.mesh), "%s: mesh %s exists" % [what, material.mesh])
		assert_true(ResourceLoader.exists(material.icon), "%s: icon %s exists" % [what, material.icon])
		assert_true(ResourceLoader.exists(WorldDataScript.icon_mask_path(material.icon)), "%s: icon mask exists" % what)
		assert_ne(str(material.description).strip_edges(), "", what)
	var tiers := _world.materials.values().map(func(m: Dictionary) -> int: return int(m.tier))
	for tier in range(1, WorldDataScript.MAX_TIER + 1):
		assert_has(tiers, tier, "there are tier %d materials" % tier)


func test_every_npc_carries_known_items() -> void:
	for npc in _world.npcs.values():
		for entry in npc.inventory:
			assert_true(_world.has_item(entry.item_id), "%s's %s is a material or an item" % [npc.id, entry.item_id])


func test_an_item_from_the_data_round_trips_through_json() -> void:
	var glowcap := Item.from_data(_world, "glowcap")
	assert_eq(glowcap.kind, Item.KIND_MATERIAL)
	assert_eq(glowcap.display_name, "Glowcap")
	assert_eq(glowcap.tier, 2)
	assert_eq(glowcap.properties, ["luminous", "alchemical"] as Array[String])
	var salve := Item.from_data(_world, "healing_salve")
	assert_eq(salve.kind, Item.KIND_ITEM)
	assert_eq(salve.base_type, "potion")
	assert_eq(salve.stats, {"healing": 15.0})
	assert_null(Item.from_data(_world, "unobtainium"))

	for item in [glowcap, salve]:
		var saved: Dictionary = JSON.parse_string(JSON.stringify(item.to_dict()))
		var again := Item.from_dict(saved)
		assert_eq(again.to_dict(), item.to_dict(), "%s round-trips" % item.id)
		assert_eq(again.tint.to_html(false), item.tint.to_html(false))


func test_a_crafted_item_needs_no_data_entry() -> void:
	var crafted := Item.from_dict({"id": "sparkblade", "kind": "item", "name": "Sparkblade", "base_type": "blade",
			"tier": 3, "tint": "#40c0ff", "stats": {"damage": 9}, "description": "It hums."})
	assert_not_null(crafted)
	assert_eq(crafted.tooltip_text(), "Sparkblade (tier 3)\ndamage 9\nIt hums.")
	assert_eq(ItemVisuals.mesh_path(crafted, _world), "res://assets/mossbrook_items/blade.glb")


func test_unreadable_items_are_refused() -> void:
	for bad in [null, {}, {"id": "x", "kind": "gem", "name": "X", "tier": 1, "tint": "#fff"},
			{"id": "x", "kind": "item", "name": "X", "tier": 1, "tint": "#fff"},
			{"id": "x", "kind": "material", "name": "X", "tier": 1, "tint": "teal-ish"}]:
		assert_ne(Item.dict_problem(bad), "", "refused: %s" % JSON.stringify(bad))
	assert_eq(Item.dict_problem({"id": "x", "kind": "material", "name": "X", "tier": 1, "tint": "#ffffff"}), "")


func test_a_tinted_item_model_takes_its_tint_on_the_tint_surfaces_only() -> void:
	var salve := Item.from_data(_world, "healing_salve")
	var model := ItemVisuals.make_model(salve, _world, 0.5)
	add_child_autofree(model)
	var tinted := 0
	var untinted := 0
	for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in instance.mesh.get_surface_count():
			var own := instance.mesh.surface_get_material(i)
			var shown := instance.get_active_material(i) as BaseMaterial3D
			if own.resource_name == ItemVisuals.TINT_MATERIAL:
				assert_eq(shown.albedo_color, salve.tint, "the tint surface shows the tint")
				tinted += 1
			else:
				assert_eq(shown.albedo_color, (own as BaseMaterial3D).albedo_color, "other surfaces keep their colour")
				untinted += 1
	assert_gt(tinted, 0)
	assert_gt(untinted, 0, "the potion has a glass neck and a cork")
	var box := model.global_transform * ItemVisuals.local_aabb(model)
	assert_almost_eq(maxf(box.size.x, maxf(box.size.y, box.size.z)), 0.5, 0.001, "scaled to the size asked")
	assert_almost_eq(box.position.y, 0.0, 0.001, "standing on y = 0")


func test_a_model_without_tint_surfaces_is_tinted_all_over() -> void:
	var hammer := Item.from_dict({"id": "redhammer", "kind": "item", "name": "Red hammer", "base_type": "hammer",
			"tier": 1, "tint": "#ff0000"})
	var model := ItemVisuals.make_model(hammer, _world)
	add_child_autofree(model)
	for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in instance.mesh.get_surface_count():
			var shown := instance.get_active_material(i) as BaseMaterial3D
			assert_eq(shown.albedo_color, Color(1, 0, 0), "multiplied by the tint")


func test_an_icon_is_tinted_through_its_mask() -> void:
	var glowcap := Item.from_data(_world, "glowcap")
	var rect: TextureRect = autofree(TextureRect.new())
	ItemVisuals.setup_icon(rect, glowcap, _world)
	assert_not_null(rect.texture)
	assert_eq(rect.texture.resource_path, "res://assets/mossbrook_items/icons/mushroom.png")
	var shader_material := rect.material as ShaderMaterial
	assert_eq(shader_material.shader, ItemVisuals.ICON_SHADER)
	assert_eq(shader_material.get_shader_parameter(&"tint"), glowcap.tint)
	assert_eq((shader_material.get_shader_parameter(&"tint_mask") as Texture2D).resource_path,
			"res://assets/mossbrook_items/icons/mushroom_mask.png")
	var mask := (shader_material.get_shader_parameter(&"tint_mask") as Texture2D).get_image()
	var white := 0
	for y in range(0, mask.get_height(), 4):
		for x in range(0, mask.get_width(), 4):
			white += 1 if mask.get_pixel(x, y).r > 0.5 else 0
	assert_gt(white, 0, "the mask marks the cap")


func test_every_item_model_faces_out_and_stands_on_the_ground() -> void:
	var names := PackedStringArray()
	for file in DirAccess.get_files_at(ITEMS_DIR):
		if file.get_extension() == "glb":
			names.append(file.get_basename())
	assert_eq(names.size(), 22, "the item models generate_props.gd writes")
	for model_name in names:
		var model: Node3D = load(ITEMS_DIR + model_name + ".glb").instantiate()
		var inward := 0
		var faces := 0
		var tint_surfaces := 0
		for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := instance.mesh
			for surface in mesh.get_surface_count():
				if mesh.surface_get_material(surface).resource_name == ItemVisuals.TINT_MATERIAL:
					tint_surfaces += 1
				var arrays := mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for i in range(0, indices.size(), 3):
					var a := vertices[indices[i]]
					var b := vertices[indices[i + 1]]
					var c := vertices[indices[i + 2]]
					faces += 1
					# Godot's front faces wind clockwise.
					if (c - a).cross(b - a).dot(normals[indices[i]]) <= 0.0:
						inward += 1
		assert_gt(faces, 0, "%s has faces" % model_name)
		assert_eq(inward, 0, "%s: faces wound against their normals" % model_name)
		assert_eq(tint_surfaces, 1, "%s has one tinted surface" % model_name)
		var box := ItemVisuals.local_aabb(model)
		assert_almost_eq(box.position.y, 0.0, 0.01, "%s stands on y = 0" % model_name)
		assert_lt(maxf(box.size.x, maxf(box.size.y, box.size.z)), 2.1, "%s is hand-sized" % model_name)
		model.free()
