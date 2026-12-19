extends GutTest
## The item data (data/items/), the Item class and how items look
## (ItemVisuals, the models in res://assets/mossbrook_items/ and their
## icons, and gear drawn as its gear piece in up to three tints):
## docs/DESIGN.md, "Items".

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const ITEMS_DIR := "res://assets/mossbrook_items/"
const BASE_TYPE_IDS: Array[String] = ["blade", "spear", "hammer", "staff", "gauntlet", "goggles", "amulet",
	"potion", "gadget", "tool", "trinket", "food", "jerkin", "breastplate", "cap", "headscarf",
	"helmet", "great_helm"]
## Worn base type -> [slot, gear piece].
const WORN := {
	"blade": ["weapon", "sword"], "hammer": ["weapon", "hammer"], "staff": ["weapon", "staff"],
	"jerkin": ["chest", "leather_jerkin"],
	"breastplate": ["chest", "iron_breastplate"], "cap": ["head", "cap"], "headscarf": ["head", "headscarf"], "helmet": ["head", "open_helmet"],
	"great_helm": ["head", "full_helm"],
}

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
	assert_eq(ItemVisuals.mesh_path(crafted, _world), "res://assets/gear/sword.glb")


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
	var pick := Item.from_dict({"id": "redpick", "kind": "item", "name": "Red pick", "base_type": "tool",
			"tier": 1, "tint": "#ff0000"})
	var model := ItemVisuals.make_model(pick, _world)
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
	assert_eq(names.size(), 21, "the item models generate_props.gd writes")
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


## Two faces of different colours lying in the same plane, facing the same
## way and overlapping z-fight: in the game, and in the icon and its mask
## (#67, the gauntlet's open end; #71, the amulet's underside).
func test_no_item_model_has_overlapping_coplanar_faces_of_different_colours() -> void:
	for file in DirAccess.get_files_at(ITEMS_DIR):
		if file.get_extension() != "glb":
			continue
		var model: Node3D = load(ITEMS_DIR + file).instantiate()
		var surfaces: Array[PackedVector3Array] = []
		for instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var at := Transform3D()
			var node: Node = instance
			while node != model:
				at = (node as Node3D).transform * at
				node = node.get_parent()
			for surface in instance.mesh.get_surface_count():
				var arrays := instance.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var triangles := PackedVector3Array()
				for index: int in arrays[Mesh.ARRAY_INDEX]:
					triangles.append(at * vertices[index])
				surfaces.append(triangles)
		var clashes := 0
		for s in surfaces.size():
			for t in range(s + 1, surfaces.size()):
				for i in range(0, surfaces[s].size(), 3):
					for j in range(0, surfaces[t].size(), 3):
						if _faces_overlap(surfaces[s].slice(i, i + 3), surfaces[t].slice(j, j + 3)):
							clashes += 1
		assert_eq(clashes, 0, "%s: overlapping coplanar faces of different colours" % file)
		model.free()


## Whether two triangles lie in one plane, face the same way and share some
## area (not just an edge or a corner).
func _faces_overlap(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	var normal_a := (a[2] - a[0]).cross(a[1] - a[0])
	var normal_b := (b[2] - b[0]).cross(b[1] - b[0])
	if normal_a.length() < 1e-9 or normal_b.length() < 1e-9:
		return false
	normal_a = normal_a.normalized()
	if normal_a.dot(normal_b.normalized()) < 0.999:
		return false
	for p in b:
		if absf(normal_a.dot(p - a[0])) > 1e-4:
			return false
	# Separating axes in the plane: one across each edge.
	for triangle in [a, b]:
		for k in 3:
			var axis := normal_a.cross(triangle[(k + 1) % 3] - triangle[k])
			var min_a := INF
			var max_a := -INF
			var min_b := INF
			var max_b := -INF
			for p in a:
				min_a = minf(min_a, axis.dot(p))
				max_a = maxf(max_a, axis.dot(p))
			for p in b:
				min_b = minf(min_b, axis.dot(p))
				max_b = maxf(max_b, axis.dot(p))
			if minf(max_a, max_b) - maxf(min_a, min_b) < 1e-6:
				return false
	return true


func test_worn_base_types_name_their_slot_and_gear_piece_and_the_rest_are_not_worn() -> void:
	for id in BASE_TYPE_IDS:
		var base_type: Dictionary = _world.get_base_type(id)
		if WORN.has(id):
			assert_eq([base_type.get("slot"), base_type.get("gear")], WORN[id], "%s is worn" % id)
			var piece := GearPiece.find(base_type.gear)
			assert_eq(piece.slot, base_type.slot, "%s's piece goes in its slot" % id)
			assert_eq(base_type.mesh, "res://assets/gear/%s.glb" % piece.id, "%s is drawn as its piece" % id)
			assert_eq(base_type.tint, "#" + piece.tints.primary.to_html(false), "%s's tint is the piece's primary" % id)
		else:
			assert_false(base_type.has("slot") or base_type.has("gear"), "%s is not worn" % id)


func test_the_ready_made_gear_items_have_three_colours() -> void:
	for id in ["leather_jerkin", "iron_breastplate", "felt_cap", "open_helmet", "full_helm", "iron_sword",
			"smiths_hammer", "leafcarved_staff"]:
		var item := Item.from_data(_world, id)
		assert_not_null(item, id)
		assert_ne(ItemVisuals.slot_of(item, _world), "", "%s is worn" % id)
		assert_eq(item.gear_tints().keys(), ["primary", "secondary", "trim"], "%s has three colours" % id)
	var jerkin := Item.from_data(_world, "leather_jerkin")
	assert_eq(jerkin.tint.to_html(false), "7a5236", "the primary is the tint")
	assert_eq(jerkin.tints.secondary.to_html(false), "3f2a1c")
	assert_eq(jerkin.tints.trim.to_html(false), "b89255")


func test_a_gear_item_round_trips_its_three_colours() -> void:
	var jerkin := Item.from_dict({"id": "crafted_red_jerkin", "kind": "item", "name": "Red jerkin",
			"base_type": "jerkin", "tier": 1, "tint": "#aa2020",
			"tints": {"primary": "#aa2020", "secondary": "#202020", "trim": "#d0a050"}})
	var saved: Dictionary = JSON.parse_string(JSON.stringify(jerkin.to_dict()))
	assert_eq(saved.tint, "#aa2020", "the primary is also the tint, for anything that reads one colour")
	assert_eq(saved.tints, {"primary": "#aa2020", "secondary": "#202020", "trim": "#d0a050"})
	var again := Item.from_dict(saved)
	assert_eq(again.to_dict(), jerkin.to_dict())
	assert_eq(again.gear_tints(), {"primary": Color.html("#aa2020"), "secondary": Color.html("#202020"),
			"trim": Color.html("#d0a050")})


func test_a_saved_item_with_bad_colours_keeps_only_the_good_ones() -> void:
	var item := Item.from_dict({"id": "x", "kind": "item", "name": "X", "base_type": "jerkin", "tier": 1,
			"tint": "#112233", "tints": {"secondary": "not a colour", "trim": 7, "glow": "#ffffff"}})
	assert_eq(item.gear_tints(), {"primary": Color.html("#112233")}, "nothing raw gets through")


func test_an_old_single_tint_item_still_looks_the_same() -> void:
	# A potion saved before gear had colours: one tint, a one-channel icon.
	var salve := Item.from_dict({"id": "healing_salve", "kind": "item", "name": "Healing salve",
			"base_type": "potion", "tier": 1, "tint": "#6aa860", "stats": {"healing": 15}})
	assert_eq(salve.gear_tints(), {"primary": Color.html("#6aa860")}, "the tint is the primary colour")
	assert_false(salve.to_dict().has("tints"), "and it saves as it was")
	var rect: TextureRect = autofree(TextureRect.new())
	ItemVisuals.setup_icon(rect, salve, _world)
	var shader_material := rect.material as ShaderMaterial
	assert_eq(shader_material.get_shader_parameter(&"tint"), Color.html("#6aa860"), "tinted as before")
	assert_ne(shader_material.get_shader_parameter(&"three_channels"), true, "through its one-channel mask")
	assert_eq(rect.texture.resource_path, "res://assets/mossbrook_items/icons/potion.png")

	# A blade crafted before blades were worn: its tint becomes the sword's primary.
	var old_blade := Item.from_dict({"id": "crafted_sparkblade", "kind": "item", "name": "Sparkblade",
			"base_type": "blade", "tier": 3, "tint": "#40c0ff", "stats": {"damage": 9}})
	var colours := ItemVisuals.gear_colours(old_blade, _world)
	var sword := GearPiece.find("sword")
	assert_eq(colours.primary, Color.html("#40c0ff"), "its tint is the primary")
	assert_eq(colours.secondary, sword.tints.secondary, "the piece's own secondary")
	assert_eq(colours.trim, sword.tints.trim, "and trim")


func test_a_gear_icon_is_tinted_per_channel() -> void:
	var jerkin := Item.from_data(_world, "leather_jerkin")
	jerkin.tint = Color.html("#aa2020")
	jerkin.tints = {"secondary": Color.html("#202020")}
	var rect: TextureRect = autofree(TextureRect.new())
	ItemVisuals.setup_icon(rect, jerkin, _world)
	assert_eq(rect.texture.resource_path, "res://assets/gear/icons/leather_jerkin.png")
	var shader_material := rect.material as ShaderMaterial
	assert_true(shader_material.get_shader_parameter(&"three_channels"))
	assert_eq(shader_material.get_shader_parameter(&"tint"), Color.html("#aa2020"), "primary")
	assert_eq(shader_material.get_shader_parameter(&"tint_secondary"), Color.html("#202020"), "secondary")
	assert_eq(shader_material.get_shader_parameter(&"tint_trim"), GearPiece.find("leather_jerkin").tints.trim,
			"a channel the item leaves out is the piece's")
	var mask := (shader_material.get_shader_parameter(&"tint_mask") as Texture2D).get_image()
	var channels := [0, 0, 0]
	for y in range(0, mask.get_height(), 2):
		for x in range(0, mask.get_width(), 2):
			var c := mask.get_pixel(x, y)
			for i in 3:
				channels[i] += 1 if [c.r, c.g, c.b][i] > 0.5 and [c.r, c.g, c.b].max() == [c.r, c.g, c.b][i] else 0
	assert_gt(channels[0], 0, "the mask marks a primary area")
	assert_gt(channels[1] + channels[2], 0, "and a secondary or trim area")


func test_every_gear_icon_has_a_three_channel_mask() -> void:
	for id in WORN:
		var icon: String = _world.get_base_type(id).icon
		var mask: Image = load(WorldDataScript.icon_mask_path(icon)).get_image()
		var coloured := false
		for y in range(0, mask.get_height(), 2):
			for x in range(0, mask.get_width(), 2):
				var c := mask.get_pixel(x, y)
				coloured = coloured or absf(c.r - c.g) > 0.5 or absf(c.g - c.b) > 0.5
		assert_true(coloured, "%s's mask has more than one channel" % id)


func test_a_gear_item_model_is_its_piece_in_its_colours() -> void:
	var helmet := Item.from_data(_world, "open_helmet")
	var model := ItemVisuals.make_model(helmet, _world, 0.3)
	add_child_autofree(model)
	var piece: MeshInstance3D = model.find_child("Piece", true, false)
	assert_eq(piece.mesh, GearPiece.find("open_helmet").get_mesh(), "the gear piece's mesh")
	assert_eq(piece.get_instance_shader_parameter(&"tint_primary"), helmet.tint)
	assert_eq(piece.get_instance_shader_parameter(&"tint_trim"), helmet.tints.trim)


func test_an_item_keeps_its_owner_until_it_is_back_with_them() -> void:
	var plain := Item.from_data(_world, "iron_sword")
	assert_eq(plain.owner, "")
	assert_false(plain.to_dict().has("owner"))
	var stolen := plain.owned_by("brannoc")
	assert_eq(plain.owner, "", "a copy")
	var again := Item.from_dict(JSON.parse_string(JSON.stringify(stolen.to_dict())))
	assert_eq(again.owner, "brannoc")
	assert_eq(again.to_dict(), stolen.to_dict())
	assert_eq([again.tint, again.tints], [plain.tint, plain.tints])
	assert_false(again.stacks_with(plain))
	assert_eq(again.handed_to("marta").owner, "brannoc", "in other hands it is still his")
	assert_eq(again.handed_to("brannoc").owner, "")
