extends GutTest
## The painterly prop shader (scenes/world/painterly_prop.gdshader, #85;
## docs/DESIGN.md, "Art direction"): an albedo, a subtle normal map for broad
## forms, and the banded light characters use too
## (scenes/shaders/painterly_light.gdshaderinc), without the characters' skin
## scatter, vertex-colour occlusion or body zones.
##
## The uniform checks read the shader's uniform list, which Godot fills under
## --headless too. Instance uniforms (the characters' hidden_zones) are not in
## that list, so those are checked in the shader code.
##
## The look test draws the KayKit crate three times, lit from the side: with
## its own material, with the prop shader, and with the prop shader and a
## normal map of broad bumps (made here from noise; nothing is committed).
## The KayKit crate's UVs point into a shared colour atlas, where each face
## is a thin sliver, so a normal map would smear along it. The two
## prop-shader crates are therefore re-unwrapped first, by projecting each
## face onto its nearest axis plane, as a pipeline prop is unwrapped, and
## coloured by the atlas's mean colour over the crate (their tint), so the
## two differ only in the normal map. Run with a display (xvfb-run, not --headless) to render it, check that the
## normal map shades the crate, and save it to
## user://screenshots/painterly_prop.png; headless, it checks the scene only.

const SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const LIGHT_INCLUDE := "res://scenes/shaders/painterly_light.gdshaderinc"
const CHARACTER_INCLUDE := "res://scenes/characters/painterly.gdshaderinc"
const CHARACTER_SHADERS: Array[String] = [
	"res://scenes/characters/painterly.gdshader",
	"res://scenes/characters/painterly_cutout.gdshader",
	"res://scenes/characters/painterly_eye.gdshader",
	"res://scenes/characters/painterly_gear.gdshader",
]
const CRATE := preload("res://scenes/world/props/crate_big.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

## The uniforms of the shared banded light.
const LIGHT_UNIFORMS: Array[String] = [
	"bands", "band_softness", "wrap", "shadow_floor",
	"rim_color", "rim_strength", "rim_width", "highlight_strength", "highlight_size",
	"gi_fill_color", "gi_fill_strength", "gi_fill_night", "gi_fill_night_end",
]
## The characters' own uniforms, which a prop must not have.
const CHARACTER_ONLY: Array[String] = ["scatter_color", "scatter_strength", "ao_strength", "hidden_zones"]

## The look test: one panel per crate, side by side.
## The camera is orthographic, VIEW_HEIGHT metres high, so the crates are
## a panel apart and each panel frames its crate the same way.
const PANEL_SIZE := Vector2i(480, 480)
const VIEW_HEIGHT := 1.9
## The re-unwrapped crate: UV 0 to 1 spans this many metres.
const UNWRAP_SIZE := 1.2
## The normal map's noise: soft bumps a quarter of a metre or so across.
const NORMAL_MAP_SIZE := 1024
const NOISE_FREQUENCY := 0.006
const BUMP_SCALE := 6.0


func _uniform_names(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	for uniform in shader.get_shader_uniform_list(true):
		names.append(uniform.name)
	return names


func _code(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func test_the_prop_shader_has_an_albedo_and_a_normal_map() -> void:
	var names := _uniform_names(SHADER)
	for uniform in ["albedo_texture", "tint", "normal_texture", "normal_strength"]:
		assert_has(names, uniform, "the prop shader has %s" % uniform)
	assert_true(RegEx.create_from_string("uniform sampler2D normal_texture\\s*:[^;]*hint_normal").search(SHADER.code) != null,
			"normal_texture is a normal map (hint_normal), so it defaults to flat")
	assert_string_contains(SHADER.code, "NORMAL_MAP_DEPTH = normal_strength", false)


func test_the_normal_map_is_subtle_by_default() -> void:
	var found := RegEx.create_from_string("uniform float normal_strength[^=]*=\\s*([0-9.]+)").search(SHADER.code)
	assert_not_null(found, "normal_strength has a default")
	if found:
		assert_almost_eq(found.get_string(1).to_float(), 0.5, 0.0001, "normal_strength defaults low (broad forms only)")


func test_the_prop_shader_has_none_of_the_character_only_parts() -> void:
	var names := _uniform_names(SHADER)
	for uniform in CHARACTER_ONLY:
		assert_does_not_have(names, uniform, "the prop shader has no %s" % uniform)
	# The code a prop compiles: its own and the shared light's.
	var code := SHADER.code + _code(LIGHT_INCLUDE)
	for uniform in CHARACTER_ONLY:
		assert_false(code.contains(uniform), "no %s in the prop shader's code" % uniform)
	assert_null(RegEx.create_from_string("\\bCOLOR\\b").search(code), "a prop reads no vertex colour")
	assert_false(code.contains(CHARACTER_INCLUDE), "a prop doesn't include the character shader")


func test_props_and_characters_share_the_banded_light() -> void:
	assert_string_contains(SHADER.code, LIGHT_INCLUDE, false)
	assert_string_contains(_code(CHARACTER_INCLUDE), LIGHT_INCLUDE, false)
	var prop_names := _uniform_names(SHADER)
	for path in CHARACTER_SHADERS:
		var names := _uniform_names(load(path) as Shader)
		for uniform in LIGHT_UNIFORMS:
			assert_has(names, uniform, "%s has %s" % [path.get_file(), uniform])
			assert_has(prop_names, uniform, "the prop shader has %s" % uniform)
		for uniform in ["scatter_color", "scatter_strength", "ao_strength"]:
			assert_has(names, uniform, "%s keeps its %s" % [path.get_file(), uniform])
	# The light is declared once, in the shared include.
	assert_false(_code(CHARACTER_INCLUDE).contains("uniform float bands"), "the characters don't declare their own bands")
	assert_false(SHADER.code.contains("uniform float bands"), "nor does the prop shader")


func test_a_crate_in_the_prop_shader_side_by_side() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(PANEL_SIZE.x * 3, PANEL_SIZE.y)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	# The sun from the left, a little in front and above, so the crate's
	# front and top fall in different bands.
	var sun: DirectionalLight3D = environment.get_node("Sun")
	sun.shadow_enabled = false
	sun.basis = Basis.looking_at(Vector3(1.0, -0.55, -0.45))

	var crates: Array[MeshInstance3D] = []
	for i in 3:
		var crate: Node3D = CRATE.instantiate()
		crate.position = Vector3((i - 1) * VIEW_HEIGHT, 0.0, 0.0)
		crate.rotation_degrees.y = 20.0
		viewport.add_child(crate)
		crates.append(crate.find_children("*", "MeshInstance3D", true, false)[0])
	var original := crates[0].mesh.surface_get_material(0) as StandardMaterial3D
	assert_not_null(original, "the KayKit crate has a standard material")
	var arrays := crates[0].mesh.surface_get_arrays(0)
	assert_not_null(arrays[Mesh.ARRAY_TANGENT], "the crate has tangents, so a normal map can bend its normals")

	var unwrapped := _unwrapped(crates[0].mesh)
	assert_not_null(unwrapped.surface_get_arrays(0)[Mesh.ARRAY_TANGENT], "the unwrapped crate has tangents")
	var plain := ShaderMaterial.new()
	plain.shader = SHADER
	plain.set_shader_parameter(&"tint", _mean_color(crates[0].mesh, original))
	var mapped := plain.duplicate() as ShaderMaterial
	mapped.set_shader_parameter(&"normal_texture", _broad_normal_map())
	for i in [1, 2]:
		crates[i].mesh = unwrapped
	crates[1].material_override = plain
	crates[2].material_override = mapped
	assert_eq(mapped.shader, SHADER)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = VIEW_HEIGHT
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	viewport.add_child(camera)
	camera.position = Vector3(0.0, 1.9, 3.2)
	camera.look_at(Vector3(0.0, 0.5, 0.0))
	camera.current = true

	if DisplayServer.get_name() == "headless":
		pass_test("headless: the look test is rendered only with a display")
		return
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/painterly_prop.png"
	image.save_png(path)
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
	var panels: Array[Image] = []
	for i in 3:
		panels.append(image.get_region(Rect2i(Vector2i(PANEL_SIZE.x * i, 0), PANEL_SIZE)))
	assert_gt(_difference(panels[1], panels[0]), 0.002, "the prop shader shades the crate its own way")
	assert_gt(_difference(panels[2], panels[1]), 0.002, "the normal map changes the crate's shading")


## [param mesh] with new UVs: each triangle projected onto the axis plane
## nearest its own, centred, [constant UNWRAP_SIZE] metres to the unit; and
## tangents for them. Opposite faces share UVs, which the tiling-free noise
## doesn't mind.
func _unwrapped(mesh: Mesh) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.create_from(mesh, 0)
	tool.deindex()
	var arrays := tool.commit_to_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var centre := mesh.get_aabb().get_center()
	var uvs := PackedVector2Array()
	uvs.resize(vertices.size())
	for t in range(0, vertices.size(), 3):
		var face := (vertices[t + 1] - vertices[t]).cross(vertices[t + 2] - vertices[t]).abs()
		for k in 3:
			var p := vertices[t + k] - centre
			var uv := Vector2(p.x, -p.y)
			if face.x >= face.y and face.x >= face.z:
				uv = Vector2(p.z, -p.y)
			elif face.y >= face.z:
				uv = Vector2(p.x, p.z)
			uvs[t + k] = uv / UNWRAP_SIZE + Vector2(0.5, 0.5)
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TANGENT] = null
	tool = SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	return tool.commit()


## The mean colour [param material]'s albedo gives [param mesh], over its
## vertices.
func _mean_color(mesh: Mesh, material: StandardMaterial3D) -> Color:
	var image := material.albedo_texture.get_image()
	if image.is_compressed():
		image.decompress()
	var size := Vector2(image.get_size())
	var sum := Color(0, 0, 0, 0)
	var uvs: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for uv in uvs:
		var pixel := Vector2i((uv * size).clamp(Vector2.ZERO, size - Vector2.ONE))
		sum += image.get_pixelv(pixel)
	return (sum / uvs.size()) * material.albedo_color


## A tangent-space normal map of soft, broad bumps, in the crate's UV space.
func _broad_normal_map() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = NOISE_FREQUENCY
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.seed = 85
	var image := noise.get_image(NORMAL_MAP_SIZE, NORMAL_MAP_SIZE)
	image.convert(Image.FORMAT_RGBA8)
	image.bump_map_to_normal_map(BUMP_SCALE)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## The mean difference of two images of the same size, per channel, 0 to 1.
func _difference(a: Image, b: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			count += 3
	return total / count
