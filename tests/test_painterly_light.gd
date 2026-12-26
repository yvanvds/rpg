extends GutTest
## The painterly light (docs/design/art-direction.md, "The painterly light"; #317): one family of shaders
## for skin, eyes, hair, gear, props and foliage, and nothing left of the light there was before, or of
## the trial of this one. How it looks is judged by eye, on the pictures of tools/render_light_review.gd.

const LIGHT_INCLUDE := "res://scenes/shaders/painterly_light.gdshaderinc"
const SURFACE_INCLUDE := "res://scenes/shaders/painterly_surface_light.gdshaderinc"
const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const PLAYER := preload("res://scenes/player/player.tscn")
## The shaders with the shared light(), and those with one of their own.
const SURFACES: Array[String] = [
	"res://scenes/characters/painterly.gdshader",
	"res://scenes/characters/painterly_skin.gdshader",
	"res://scenes/characters/painterly_cutout.gdshader",
	"res://scenes/characters/painterly_eye.gdshader",
	"res://scenes/characters/painterly_gear.gdshader",
	"res://scenes/characters/painterly_woven_gear.gdshader",
	"res://scenes/world/painterly_prop.gdshader",
	"res://scenes/world/painterly_glass.gdshader",
]
const OWN_LIGHT: Array[String] = [
	"res://scenes/characters/painterly_hair_strands.gdshader",
	"res://scenes/world/painterly_foliage.gdshader",
]
## The uniforms of the shared light, and of the surfaces' light().
const LIGHT_UNIFORMS: Array[String] = ["reach", "gi_fill_color", "gi_fill_strength", "gi_fill_night", "gi_fill_night_end", "gi_fill_dusk", "gi_fill_night_color"]
const SURFACE_UNIFORMS: Array[String] = ["shadow_warmth", "sheen_color", "sheen_strength", "sheen_power", "down_strength"]


func _code(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func _uniform_names(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	for uniform in shader.get_shader_uniform_list(true):
		names.append(uniform.name)
	return names


func test_everything_has_the_one_light() -> void:
	for path in SURFACES:
		var names := _uniform_names(load(path) as Shader)
		for uniform in LIGHT_UNIFORMS + SURFACE_UNIFORMS:
			assert_has(names, uniform, "%s has %s" % [path.get_file(), uniform])
		assert_string_contains(_code(path), "#include \"%s\"" % SURFACE_INCLUDE)
		assert_false(_code(path).contains("void light()"), "%s has no light of its own" % path.get_file())
	for path in OWN_LIGHT:
		var names := _uniform_names(load(path) as Shader)
		for uniform in LIGHT_UNIFORMS:
			assert_has(names, uniform, "%s has %s" % [path.get_file(), uniform])
		assert_string_contains(_code(path), "painterly_lit(", "of the same parts")


## The light is one family of shaders (#317): nothing is left of the one in bands, or of the trial of
## this one.
func test_no_other_light_is_left() -> void:
	var gone := RegEx.create_from_string("\\b(float bands|parameter/bands|banded|band_softness|shadow_floor" +
			"|rim_strength|rim_width|highlight_strength|scatter_strength)\\b|light_trial")
	var looked := 0
	for folder: String in ["res://scenes", "res://assets"]:
		for path: String in _files_in(folder, ["gdshader", "gdshaderinc", "tres", "tscn"]):
			looked += 1
			var found := gone.search(_code(path))
			assert_null(found, "%s: %s" % [path, found.get_string() if found != null else ""])
	assert_gt(looked, 50)


func _files_in(folder: String, extensions: Array) -> Array[String]:
	var files: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() in extensions:
			files.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		files.append_array(_files_in(folder.path_join(sub), extensions))
	return files


## A person of every race, dressed, with hair, a beard and a weapon, and the player in the village: whatever
## is drawn of them has a shader of the family.
func test_people_wear_nothing_but_this_light() -> void:
	for race: String in ["human", "elf", "dwarf"]:
		var person: Node3D = BASE_BODY.instantiate()
		add_child_autofree(person)
		var looks := CharacterAppearance.preset(race)
		looks.hair = "hair_wavy_long"
		looks.beard = "beard_full" if race == "dwarf" else ""
		assert_true(looks.apply(person))
		for piece: String in ["leather_jerkin", "sword"]:
			assert_true(CharacterGear.wear(person, GearPiece.find(piece)))
		_assert_in_the_family(person, race, 8)
	var player: Node3D = PLAYER.instantiate()
	add_child_autofree(player)
	_assert_in_the_family(player, "the player", 5)


func _assert_in_the_family(root: Node3D, who: String, least: int) -> void:
	var looked := 0
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		for surface in mesh.mesh.get_surface_count():
			looked += 1
			var material := mesh.get_active_material(surface) as ShaderMaterial
			if _assert_material(material, "%s: %s" % [who, mesh.name]):
				assert_true(material.shader.resource_path in SURFACES + OWN_LIGHT, "%s: %s has %s" % [who, mesh.name, material.shader.resource_path])
	assert_gte(looked, least, "%s is drawn" % who)


func _assert_material(material: ShaderMaterial, what: String) -> bool:
	assert_not_null(material, "%s has a painterly material" % what)
	return material != null
