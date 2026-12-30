class_name LampGlow
extends MultiMeshInstance3D
## The shine round the knots of all lamp trees on the continent (#458; docs/design/trees-and-foliage.md, "The trees that mages made"), near by and from afar: a sheet for each, which
## scenes/world/lamp_halo.gdshader turns to the camera and has light up at dusk. All are drawn in one go; [EmberLights] gives the nearest a real light.

const SHADER := preload("res://scenes/world/lamp_halo.gdshader")
const KNOT := preload("res://scenes/world/lamp_knot.gdshader")
const CONTINENT := AABB(Vector3(-10000, -500, -10000), Vector3(20000, 3000, 20000))


## Round the knots at those [param places], each with the size of its tree.
static func of(places: PackedVector3Array, sizes: PackedFloat32Array) -> LampGlow:
	var glow := LampGlow.new()
	var quad := QuadMesh.new()
	var material := ShaderMaterial.new()
	material.shader = SHADER
	quad.material = material
	var sheets := MultiMesh.new()
	sheets.transform_format = MultiMesh.TRANSFORM_3D
	sheets.mesh = quad
	sheets.instance_count = places.size()
	for i in places.size():
		sheets.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sizes[i]), places[i]))
	glow.multimesh = sheets
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	glow.custom_aabb = CONTINENT
	return glow


## The middle of the knot of a lamp tree with that [param mesh] that gives light, or [constant Vector3.INF] for any other tree, and for a dead one.
static func knot_of(mesh: Mesh) -> Vector3:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		if material != null and material.shader == KNOT:
			var box := AABB()
			for place: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				box = AABB(place, Vector3.ZERO) if box == AABB() else box.expand(place)
			return box.get_center()
	return Vector3.INF


## How much the lamp tree that stands at [param place] is lit, 0 to 1, when the day has begun so far ([member SunCycle.shown_twilight]): as lamp_light.gdshaderinc has it.
static func lit(place: Vector3, day: float) -> float:
	var own := 0.5 + 0.5 * sin(0.13 * place.x + 0.17 * place.z)
	return 1.0 - smoothstep(0.55 + 0.2 * own, 0.8 + 0.2 * own, day)
