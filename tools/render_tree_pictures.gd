extends SceneTree
## Takes the pictures that a forest is drawn with from afar (#408; docs/design/trees-and-foliage.md, "From afar"), for
## scenes/world/tree_far.gdshader: of each kind that data/world/forests.json has, and each bush of data/world/meadows.json, from eight sides and four heights, straight on.
##
## A kind that is like another, with ivy, has the pictures of that one ([method TreeField.pictured]).
##
## They have no light and no colour of their own leaves, for those differ from tree to tree and from hour to hour. In
## assets/trees/far/ it writes, for each kind,
##
## - <kind>_looks.webp: how light a place is (a square root), how ripe the leaf there is, or how warm the bark (or, of bark that
##   glows, how much it does), and whether it is bark; and how much of it there is;
## - <kind>_faces.webp, half as large: the way that it faces.
##
## A run takes those named with --only, all with --all, or else those that are missing or draft in the manifest; it refuses to
## overwrite approved ones without --force (tools/asset_manifest.gd). Take them anew when the tree changes. It needs a real renderer:
##
##     xvfb-run -a godot --path . -s tools/render_tree_pictures.gd -- --only beech_old
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")
const FORESTS := "res://data/world/forests.json"
const MEADOWS := "res://data/world/meadows.json"
const FOLIAGE := preload("res://scenes/world/painterly_foliage.gdshader")
const TURNS := 8
const TILTS := 4
const TILT := 25.0
## Pixels along each picture, and how many times larger it is drawn.
const SIZE := 256
const LARGER := 4
const QUALITY := 0.9
const LANTERN_BARK := preload("res://scenes/world/lantern_bark.gdshader")
const SHIMMER := preload("res://scenes/world/gate_shimmer.gdshader")
## The knot of a lamp tree (#458): what glows on it, as light as pale wood.
const KNOT := """shader_type spatial;
render_mode unshaded;

void fragment() {
	ALBEDO = FOR_PICTURE == 1 ? vec3(1.2, 1.0, 1.0) : NORMAL * 0.5 + 0.5;
}
"""
## Drops (#455) as what glows on bark, and a little larger, or they would be less than a pixel.
const DROPS := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

void vertex() {
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX[0].xyz * (UV.x - 0.5) + INV_VIEW_MATRIX[1].xyz * (0.5 - UV.y))) * max(1.5 * UV2.x, 0.075);
}

void fragment() {
	if (length(UV - 0.5) > 0.5) {
		discard;
	}
	ALBEDO = FOR_PICTURE == 1 ? vec3(1.2, 1.0, 1.0) : vec3(0.5, 0.5, 1.0);
}
"""
const BARK := """shader_type spatial;
render_mode unshaded;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
// Of scenes/world/glowing_bark.gdshader: such bark has how much it glows, instead of how warm it is.
uniform float glow_strength = 0.0;
// Of a tree on which something else glows.
uniform bool is_dark = false;

void fragment() {
	vec3 bark = (texture(albedo_texture, UV) * tint).rgb;
	float light = max(dot(bark, vec3(0.2126, 0.7152, 0.0722)), 0.001);
	float other = glow_strength > 0.0 ? texture(albedo_texture, UV).a : 0.5 + (bark.r - bark.b) / (2.2 * light);
	ALBEDO = FOR_PICTURE == 1 ? vec3(3.0 * light, is_dark ? 0.0 : other, 1.0) : NORMAL * 0.5 + 0.5;
}
"""
## The mean of what was drawn larger; and round it, where there is nothing, the same colours, for the picture's own smaller ones.
const SMALLER := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D drawn : filter_nearest, repeat_disable;
uniform int times;
uniform bool is_light;
// Of a kind on which only a part glows: what is round a thin trunk is mixed with it from afar, and must not glow either.
uniform bool is_dark = false;

vec4 mean(ivec2 place, int size) {
	vec4 sum = vec4(0.0);
	for (int y = 0; y < times; y++) {
		for (int x = 0; x < times; x++) {
			vec4 one = texelFetch(drawn, clamp(place * times + ivec2(x, y), ivec2(0), ivec2(size - 1)), 0);
			sum += vec4(one.rgb, 1.0) * step(0.5, one.a);
		}
	}
	return sum;
}

void fragment() {
	int size = textureSize(drawn, 0).x;
	ivec2 place = ivec2(UV * float(size / times));
	vec4 sum = mean(place, size);
	float covered = sum.a / float(times * times);
	for (int ring = 1; ring < 9 && sum.a < 1.0; ring++) {
		for (int side = 0; side < 8; side++) {
			sum += mean(place + ivec2(round(vec2(cos(float(side) * PI / 4.0), sin(float(side) * PI / 4.0)) * float(ring))), size);
		}
	}
	vec3 found = sum.a < 1.0 ? vec3(0.25, is_dark ? 0.0 : 0.5, 0.0) : sum.rgb / sum.a;
	found.r = is_light ? sqrt(clamp(found.r / 3.0, 0.0, 1.0)) : found.r;
	COLOR = vec4(found, covered);
}
"""

var _large: SubViewport
var _small: SubViewport
var _camera: Camera3D
var _smaller := ShaderMaterial.new()


func _init() -> void:
	physics_interpolation = false
	var owned := {}
	for id: String in JSON.parse_string(FileAccess.get_file_as_string(FORESTS)).kinds.merged(JSON.parse_string(FileAccess.get_file_as_string(MEADOWS)).bushes):
		if TreeField.pictured(id) != id:
			continue
		owned[id] = [TreeField.LOOKS % id, TreeField.FACES % id]
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("render_tree_pictures.gd", owned, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	_take_all.call_deferred(build, manifest)


func _take_all(ids: Array, manifest: RefCounted) -> void:
	RenderingServer.global_shader_parameter_set(&"wind_bends", 0.0)
	_large = _viewport(SIZE * LARGER)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_large.add_child(world_environment)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.1
	_camera.far = 400.0
	_large.add_child(_camera)
	_small = _viewport(SIZE)
	var rect := ColorRect.new()
	rect.size = Vector2.ONE * SIZE
	_smaller.shader = Shader.new()
	_smaller.shader.code = SMALLER
	_smaller.set_shader_parameter(&"drawn", _large.get_texture())
	_smaller.set_shader_parameter(&"times", LARGER)
	rect.material = _smaller
	_small.add_child(rect)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TreeField.LOOKS.get_base_dir()))
	var written: Array = []
	var failed := false
	for id: String in ids:
		for pass_number in [1, 2]:
			var sheet := await _take(id, pass_number)
			var path: String = (TreeField.LOOKS if pass_number == 1 else TreeField.FACES) % id
			if pass_number == 2:
				sheet.resize(sheet.get_width() / 2, sheet.get_height() / 2, Image.INTERPOLATE_TRILINEAR)
				sheet.convert(Image.FORMAT_RGB8)
			if sheet.save_webp(path, true, QUALITY) == OK:
				written.append(path)
				_say_how_to_import(path, pass_number == 2)
			else:
				failed = true
		print("%s is taken" % id)
	manifest.record(written, "res://tools/render_tree_pictures.gd")
	quit(1 if failed else 0)


static func _viewport_settings(viewport: SubViewport, size: int) -> void:
	viewport.size = Vector2i.ONE * size
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.use_hdr_2d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _viewport(size: int) -> SubViewport:
	var viewport := SubViewport.new()
	_viewport_settings(viewport, size)
	root.add_child(viewport)
	return viewport


## All pictures of a kind on one sheet: a row for each height, from level with it upward.
func _take(id: String, pass_number: int) -> Image:
	_smaller.set_shader_parameter(&"is_light", pass_number == 1)
	var tree: Node3D = (load(TreeField.TREES % id) as PackedScene).instantiate()
	var mesh := TreeField.meshes_of(tree)[0]
	tree.free()
	var is_dark := TreeField.has_drops(mesh) or LampGlow.knot_of(mesh).is_finite()
	_smaller.set_shader_parameter(&"is_dark", is_dark and pass_number == 1)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	for surface in mesh.get_surface_count():
		shown.set_surface_override_material(surface, _for_picture(mesh.surface_get_material(surface), pass_number, is_dark))
	_large.add_child(shown)
	shown.set_instance_shader_parameter(ProceduralTree.LEAF_COLOR_PARAMETER, Vector3.ONE * 0.2)
	var about := TreeField.picture_of(mesh)
	_camera.size = about.x
	var sheet := Image.create_empty(SIZE * TURNS, SIZE * TILTS, false, Image.FORMAT_RGBA8)
	for tilt in TILTS:
		for turn in TURNS:
			var way := Vector3(0, 0, 1).rotated(Vector3.RIGHT, -deg_to_rad(tilt * TILT)).rotated(Vector3.UP, TAU * turn / TURNS)
			var middle := Vector3(0, about.y, 0)
			_camera.look_at_from_position(middle + way * 150.0, middle)
			# The one draws what the other makes smaller.
			for frame in 3:
				await process_frame
			var picture := _small.get_texture().get_image()
			picture.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(picture, Rect2i(0, 0, SIZE, SIZE), Vector2i(turn, tilt) * SIZE)
	shown.queue_free()
	return sheet


## [param material] of a tree, showing what the picture has to say instead of what it looks like. With [param with_drops] those glow, and not its bark.
static func _for_picture(material: ShaderMaterial, pass_number: int, with_drops := false) -> ShaderMaterial:
	var shader := Shader.new()
	var define := "#define FOR_PICTURE %d\n" % pass_number
	if material.shader == FOLIAGE:
		shader.code = FOLIAGE.code.replace("render_mode cull_disabled;", "render_mode cull_disabled, unshaded;\n" + define)
	elif material.shader == LANTERN_BARK:
		shader.code = LANTERN_BARK.code.replace("shader_type spatial;\n", "shader_type spatial;\nrender_mode unshaded;\n" + define)
	elif material.shader == TreeField.DROPS:
		shader.code = DROPS.replace("shader_type spatial;\n", "shader_type spatial;\n" + define)
	elif material.shader == LampGlow.KNOT:
		shader.code = KNOT.replace("render_mode unshaded;\n", "render_mode unshaded;\n" + define)
	elif material.shader == SHIMMER:
		# From afar there is none.
		shader.code = "shader_type spatial;\nvoid fragment() { discard; }"
	else:
		shader.code = BARK.replace("render_mode unshaded;\n", "render_mode unshaded;\n" + define)
	var found := ShaderMaterial.new()
	found.shader = shader
	for uniform: Dictionary in shader.get_shader_uniform_list():
		var value: Variant = material.get_shader_parameter(uniform.name)
		if value != null:
			found.set_shader_parameter(uniform.name, value)
	if with_drops:
		found.set_shader_parameter(&"is_dark", true)
	return found


## How Godot imports a picture, if it has no .import file yet: it adds the rest itself.
static func _say_how_to_import(path: String, faces: bool) -> void:
	if FileAccess.file_exists(path + ".import"):
		return
	var params := "compress/mode=2\nmipmaps/generate=true\n"
	params += "compress/normal_map=1\n" if faces else "compress/normal_map=2\nmipmaps/preserve_alpha_test_coverage=true\nmipmaps/alpha_test_threshold=0.5\n"
	var file := FileAccess.open(path + ".import", FileAccess.WRITE)
	file.store_string("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\n" + params)
