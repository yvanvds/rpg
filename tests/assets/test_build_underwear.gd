extends GutTest
## Tests for tools/blender/build_underwear.py, and for how fit_gear.py keeps what is worn on the
## skin off it, takes the slivers and folds out of a chest piece, evens out its armholes and lines them, on small samples of their own, never on a piece that the game has (#269).
## They need Blender, but not MPFB, and are skipped without Blender.

const RUN_SH := "res://tools/blender/run.sh"
const SCRATCH := "user://test_build_underwear/"

## A flat cloth of 20 by 10 cm with a seam across its middle, and a cord of 20 cm. Prints how
## large its panels are in the textures, how thick its edge is, where the cord lies in the
## textures, a ball that swells under a cloth, a cut, how the weave repeats, and a leg that is
## raised under a cloth that jumps from hip to leg.
const SAMPLE := """
import json, math, os, sys
import bmesh, bpy, numpy
from mathutils import Vector
sys.path.insert(0, %s)
import build_underwear as tool
import fit_gear

bpy.ops.wm.read_homefile(use_empty=True)
work = bmesh.new()
rows = [[work.verts.new((i * 0.01, 0.0, k * 0.01)) for i in range(21)] for k in range(11)]
for a, b in zip(rows, rows[1:]):
    for i in range(20):
        work.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
tool.mark_seams(work, {row[10] for row in rows})
cloth = tool.to_object(work, "cloth")
size, strip = tool.lay_flat(cloth)
uv = numpy.array([loop.uv for loop in cloth.data.uv_layers.active.data]) * size
halves = [uv[[l for p in cloth.data.polygons for l in p.loop_indices if (p.center.x < 0.1) == left]] for left in (True, False)]
flat = len(cloth.data.vertices)
tool.hem(cloth, size)
hemmed = tool.body_build.coords(cloth.data)
before = len(cloth.data.polygons)
tool.add_cords(cloth, lambda work: tool.tube(work, tool.curve([(0.0, -0.01, 0.0), (0.1, -0.01, 0.0), (0.2, -0.01, 0.0)]), strip, size))
cord = [p for p in cloth.data.polygons if p.index >= before]
cord_uv = numpy.array([cloth.data.uv_layers.active.data[l].uv for p in cord for l in p.loop_indices]) * size - strip
points = tool.body_build.coords(cloth.data)[sorted({v for p in cord for v in p.vertices})]

bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.1)
ball = bpy.context.object.data
faces = [tuple(p.vertices) for p in ball.polygons]
skin = tool.body_build.coords(ball)
over = skin * 1.03
from mathutils.bvhtree import BVHTree
height = fit_gear.heights(over, BVHTree.FromPolygons(skin.tolist(), faces))[0]
kept = fit_gear.keep_off(over, height, numpy.eye(len(over)), skin * 1.2, faces)
left = fit_gear.heights(kept, BVHTree.FromPolygons((skin * 1.2).tolist(), faces))[0]

work = bmesh.new()
bmesh.ops.create_grid(work, x_segments=10, y_segments=10, size=0.05)
line = tool.snap_cut(work, lambda co: co.y - 0.3 * co.x - 0.004, keep_side=1)
off_line = max(abs(v.co.y - 0.3 * v.co.x - 0.004) for v in line)
under_line = min(v.co.y - 0.3 * v.co.x - 0.004 for v in work.verts)

path = os.path.join(%s, "weave.webp")
tool.write_weave(path)
image = bpy.data.images.load(path)
image.colorspace_settings.name = "Non-Color"
weave = fit_gear.image_pixels(image)[..., :3]
step = lambda a, b: float(numpy.abs(a - b).mean(axis=(0, 2)).max())
def pipe(name, radius, rows, share):
    work = bmesh.new()
    rings = [[work.verts.new((0.1 + radius * math.cos(k * math.tau / 24), -radius * math.sin(k * math.tau / 24), 1.15 - 0.5 * i / rows))
              for k in range(24)] for i in range(rows + 1)]
    for a, b in zip(rings, rings[1:]):
        for k in range(24):
            work.faces.new((a[k], b[k], b[k - 1], a[k - 1]))
    obj = tool.to_object(work, name)
    groups = [obj.vertex_groups.new(name=bone) for bone in ("pelvis", "thigh_l", "thigh_r")]
    for vertex in obj.data.vertices:
        leg = share(vertex.co.z)
        groups[0].add([vertex.index], 1.0 - leg, "REPLACE")
        groups[1].add([vertex.index], leg, "REPLACE")
    return obj

rig = bpy.data.objects.new("rig", bpy.data.armatures.new("rig"))
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for bone, x, z in (("pelvis", 0.0, 0.95), ("spine_01", 0.0, 1.04), ("thigh_l", 0.1, 0.95), ("thigh_r", -0.1, 0.95)):
    new = rig.data.edit_bones.new(bone)
    new.head, new.tail = (x, 0.0, z), (x, 0.0, z - 0.4)
bpy.ops.object.mode_set(mode="OBJECT")
leg = pipe("leg", 0.08, 50, lambda z: float(tool.smoothstep(numpy.array(-z), -1.0, -0.9)))
loose = pipe("loose", 0.086, 20, lambda z: float(z < 0.95))

def jump():
    shares = fit_gear.limb_weights(loose, rig)[:, 0]
    return max(abs(shares[a] - shares[b]) for a, b in (edge.vertices for edge in loose.data.edges))

torn = jump()
fit_gear.mend_weights(loose, leg)
mended = jump()
rest = tool.body_build.coords(loose.data)
out = fit_gear.keep_off_in_stride(loose, rig, leg, rest, tool.body_build.coords(leg.data),
                                  numpy.array([vertex.normal for vertex in leg.data.vertices]))
stride = numpy.linalg.norm(out - rest, axis=1)

# A flat plate that is split along a seam, as a file has it, with a cut 0.1 mm beside a row of its vertices.
def plate():
    columns = [0.0, 0.01, 0.02, 0.0201, 0.03, 0.04]
    work = bmesh.new()
    for part in (columns[:4], columns[3:]):
        rows = [[work.verts.new((x, k * 0.01, 0.0)) for x in part] for k in range(5)]
        for a, b in zip(rows, rows[1:]):
            for i in range(len(part) - 1):
                work.faces.new((a[i], a[i + 1], b[i + 1]))
                work.faces.new((a[i], b[i + 1], b[i]))
    map = work.loops.layers.uv.new("UVMap")
    for face in work.faces:
        for loop in face.loops:
            loop[map].uv = (loop.vert.co.x * 10.0 + (0.5 if face.calc_center_median().x > 0.0201 else 0.0), loop.vert.co.y * 10.0)
    return tool.to_object(work, "plate")

# How upright the worst normal of [obj] is in a shape that moves each vertex a little differently.
def upright(obj):
    at = tool.body_build.coords(obj.data)
    obj.shape_key_add(name="Basis")
    key = obj.shape_key_add(name="shape")
    key.data.foreach_set("co", (at + numpy.sin(at[:, :1] * 1e5) * [[0.0002, 0.0, 0.0]]).astype(numpy.float32).ravel())
    return float(numpy.array(key.normals_vertex_get()).reshape(-1, 3)[:, 2].min())

slivered, clean = plate(), plate()
fit_gear.without_slivers(clean)
islands = {round(loop.uv.x - 10.0 * clean.data.vertices[clean.data.loops[i].vertex_index].co.x, 1)
           for i, loop in enumerate(clean.data.uv_layers.active.data)}

# A plate with a corner that is turned over its neighbours.
work = bmesh.new()
bmesh.ops.create_grid(work, x_segments=8, y_segments=8, size=0.04)
bmesh.ops.triangulate(work, faces=work.faces[:])
work.verts.ensure_lookup_table()
min(work.verts, key=lambda v: v.co.length).co.x += 0.025
folds = fit_gear.without_folds(tool.to_object(work, "folded"))

# A skin that is the torso up to x = 0 and the shoulder past it, and a plate over the torso.
def sheet(name, x_from, x_to, z):
    work = bmesh.new()
    rows = [[work.verts.new((x * 0.01, y * 0.01, z)) for x in range(x_from, x_to + 1)] for y in range(21)]
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            work.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    work.loops.layers.uv.new("UVMap")
    obj = tool.to_object(work, name)
    obj.data.materials.append(bpy.data.materials.new(name))
    obj.shape_key_add(name="Basis")
    key = obj.shape_key_add(name="shape")
    key.data.foreach_set("co", (tool.body_build.coords(obj.data) + [0.0, 0.0, 0.05]).astype(numpy.float32).ravel())
    key.value = 0.0
    obj.vertex_groups.new(name="spine").add(range(len(obj.data.vertices)), 1.0, "REPLACE")
    return obj

torso = sheet("skin", -20, 10, 0.0)
names = fit_gear.zone_names()
attribute = torso.data.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
for vertex, colour in zip(torso.data.vertices, attribute.data):
    colour.color = (1.0, 1.0, 1.0, (names.index("torso" if vertex.co.x < 0.001 else "shoulders") + 0.5) / fit_gear.zone_levels())
over_torso = sheet("over", -20, 0, 0.01)
plate_verts = len(over_torso.data.vertices)
fit_gear.add_lining(over_torso, torso, (0.25, 0.75))
lined = tool.body_build.coords(over_torso.data)[plate_verts:]
shaped = numpy.array([point.co for point in over_torso.data.shape_keys.key_blocks["shape"].data])[plate_verts:]
lining_uv = {tuple(round(c, 3) for c in over_torso.data.uv_layers.active.data[i].uv)
             for face in over_torso.data.polygons if min(face.vertices) >= plate_verts for i in face.loop_indices}

# An upright plate that ends at an armhole at x = 0, whose edge follows the arm in every other row.
work = bmesh.new()
rows = [[work.verts.new((x * 0.01, 0.0, z * 0.01)) for x in range(-20, 1)] for z in range(21)]
for a, b in zip(rows, rows[1:]):
    for i in range(20):
        work.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
rim = tool.to_object(work, "rim")
groups = [rim.vertex_groups.new(name=bone) for bone in ("spine", "upperarm_l", "upperarm_r")]
at = tool.body_build.coords(rim.data)
for vertex, (x, _, z) in enumerate(at):
    groups[1 if x > -0.025 and round(z * 100) %% 2 else 0].add([vertex], 1.0, "REPLACE")

def tear():
    weights = fit_gear.weights_of(rim)
    return max(float(numpy.abs(weights[a] - weights[b]).max()) for a, b in (edge.vertices for edge in rim.data.edges))

ragged = tear()
fit_gear.even_armholes(rim, numpy.array([(0.0, 0.0, z * 0.01) for z in range(21)]))
even = fit_gear.weights_of(rim)
edge = {height: float(even[numpy.argmin(numpy.linalg.norm(at - [0.0, 0.0, height], axis=1)), 1]) for height in (0.05, 0.15)}

print("SAMPLE " + json.dumps({
    "ragged": ragged, "evened": tear(), "arm_low": edge[0.05], "arm_high": edge[0.15],
    "even_sum": float(numpy.abs(even.sum(axis=1) - 1.0).max()), "even_far": float(even[at[:, 0] < -0.095, 0].min()),
    "folds": folds, "lining_from": float(lined[:, 0].min()), "lining_to": float(lined[:, 0].max()),
    "lining_top": float(lined[:, 2].max()), "lining_hem": float(lined[lined[:, 0] > 0.005][:, 2].min()),
    "lining_moves": float(numpy.abs(shaped - lined - [0.0, 0.0, 0.05]).max()), "lining_uv": sorted(lining_uv),
    "lining_loose": sum(not v.groups for v in over_torso.data.vertices), "lining_colours": len(over_torso.data.color_attributes),
    "plate_verts": len(clean.data.vertices), "plate_area": sum(p.area for p in clean.data.polygons), "plate_islands": len(islands),
    "slivered": upright(slivered), "clean": upright(clean),
    "torn": torn, "mended": mended, "stride": float(stride.max()), "stride_foot": float(stride[numpy.abs(rest[:, 2] - 0.75) < 0.05].max()),
    "stride_most": fit_gear.STRIDE_MOST + fit_gear.STRIDE_LAST_MOST,
    "panels": [(half.max(0) - half.min(0)).tolist() for half in halves],
    "apart": bool(halves[0][:, 0].max() < halves[1][:, 0].min() or halves[1][:, 0].max() < halves[0][:, 0].min()
                  or halves[0][:, 1].max() < halves[1][:, 1].min() or halves[1][:, 1].max() < halves[0][:, 1].min()),
    "in_square": [float(uv.min() / size), float(uv.max() / size)],
    "thick": float(numpy.ptp(hemmed[:, 1])), "edge_faces": before - 200, "flat": flat,
    "cord_wide": float(numpy.ptp(points[:, 2])), "cord_long": float(numpy.ptp(points[:, 0])),
    "cord_uv": [cord_uv.min(0).tolist(), cord_uv.max(0).tolist()],
    "height": float(height.min()), "left": float(left.min()),
    "off_line": off_line, "under_line": under_line,
    "weave_step": step(weave[:, 1:], weave[:, :-1]), "weave_wrap": step(weave[:, :1], weave[:, -1:]),
    "weave_up": float(weave[..., 2].mean())}))
"""

var _result := {}
var _ran := false


## What the sample gives, made once for all the tests. Empty, with the test pending, without Blender.
func _made() -> Dictionary:
	if OS.get_name() == "Windows" or OS.execute("sh", PackedStringArray(["-c", "command -v \"${BLENDER:-blender}\""])) != 0:
		pending("Blender is not installed")
		return {}
	if not _ran:
		_ran = true
		_result = _sample()
	if _result.is_empty():
		fail_test("no sample")
	return _result


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _sample() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var path := SCRATCH.path_join("sample.py")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(SAMPLE % [JSON.stringify(ProjectSettings.globalize_path("res://tools/blender")),
			JSON.stringify(ProjectSettings.globalize_path(SCRATCH))])
	file.close()
	var output := []
	var code := OS.execute(ProjectSettings.globalize_path(RUN_SH), PackedStringArray([ProjectSettings.globalize_path(path)]),
			output, true)
	var text := "".join(output)
	assert_eq(code, 0, text)
	for line in text.split("\n"):
		if line.begins_with("SAMPLE "):
			return JSON.parse_string(line.trim_prefix("SAMPLE "))
	fail_test("the sample printed no result:\n" + text)
	return {}


func test_the_panels_lie_flat_at_the_size_of_their_cloth() -> void:
	var made := _made()
	if made.is_empty():
		return
	for panel: Array in made.panels:
		assert_almost_eq(float(panel[0]), 0.1, 0.002, "a seam parts the cloth in two panels of 10 cm")
		assert_almost_eq(float(panel[1]), 0.1, 0.002, "as high as they are")
	assert_true(made.apart, "side by side")
	assert_between(float(made.in_square[0]), 0.0, 1.0)
	assert_between(float(made.in_square[1]), 0.0, 1.0)


func test_a_hem_gives_the_cloth_a_thickness() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_between(float(made.thick), 0.001, 0.002, "the edge is turned in")
	assert_eq(int(made.edge_faces), 60 * 3, "three faces for each part of the edge")


func test_a_cord_is_round_and_shows_its_strip_of_the_textures() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_between(float(made.cord_wide), 0.0029, 0.0035)
	assert_almost_eq(float(made.cord_long), 0.2, 0.001)
	assert_gte(float(made.cord_uv[0][0]), -0.0001)
	assert_lte(float(made.cord_uv[1][0]), 0.0641, "the strip repeats along a cord that is longer")
	assert_between(float(made.cord_uv[1][1]), 0.01, 0.02)


func test_a_shape_that_swells_does_not_come_through_the_cloth() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gt(float(made.height), 0.002)
	assert_gt(float(made.left), float(made.height) * 0.7, "the cloth stays about as far off the skin")


func test_cloth_goes_with_a_leg_that_is_raised() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_almost_eq(float(made.torn), 1.0, 0.001, "from the hip to the leg at once")
	assert_lt(float(made.mended), 0.5, "evened out")
	assert_between(float(made.stride), 0.0005, float(made.stride_most) + 0.0001, "moved out at the hip, and not too far")
	assert_lt(float(made.stride_foot), 0.0015, "hardly where the leg keeps its form")


func test_a_chest_piece_has_no_slivers_that_turn_over_in_a_shape() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_lt(float(made.slivered), 0.0, "a sliver's normal turns over, and shows as a spot (#358)")
	assert_gt(float(made.clean), 0.99, "without it they stay upright")
	assert_eq(int(made.plate_verts), 25, "one surface of 5 by 5 vertices")
	assert_almost_eq(float(made.plate_area), 0.0016, 0.00001, "whole")
	assert_eq(int(made.plate_islands), 2, "each side of the seam keeps its place in the textures")


func test_a_chest_piece_does_not_fold_over_itself() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gt(int(made.folds[0]), 0, "the sample is folded")
	assert_eq(int(made.folds[1]), 0, "and evened out (#364)")


func test_an_armhole_does_not_tear_when_the_arm_is_raised() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gt(float(made.ragged), 0.9, "in the sample one vertex of the rim follows the arm and the next doesn't")
	assert_lt(float(made.evened), 0.25, "and evened out they go together (#368)")
	assert_gt(float(made.arm_low), float(made.arm_high) + 0.02, "under the arm it follows it more than on the shoulder")
	assert_gt(float(made.arm_high), 0.05, "where it still follows it")
	assert_almost_eq(float(made.even_sum), 0.0, 0.001, "every vertex follows the bones in full")
	assert_almost_eq(float(made.even_far), 1.0, 0.0001, "the chest is left as it was")


func test_one_sees_a_lining_through_the_armhole() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gt(float(made.lining_to), 0.005, "it goes on past the middle of the faces where the skin is cut (#364)")
	assert_lt(float(made.lining_to), 0.05, "and not far down the arm")
	assert_between(float(made.lining_from), -0.131, -0.1, "and far enough in under the plate")
	assert_between(float(made.lining_top), 0.0005, 0.005, "it lies on the skin, under the plate")
	assert_lt(float(made.lining_hem), 0.0, "its edge goes into the skin")
	assert_almost_eq(float(made.lining_moves), 0.0, 0.00001, "it moves in a shape as the skin does")
	assert_eq(int(made.lining_loose), 0, "every vertex follows the bones")
	assert_eq(int(made.lining_colours), 0, "the skin's colours stay with the skin")
	assert_eq(made.lining_uv.size(), 1, "it has one colour")


func test_a_cut_runs_along_its_line() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_almost_eq(float(made.off_line), 0.0, 0.0002)
	assert_gt(float(made.under_line), -0.0002, "nothing is left on the other side")


func test_the_weave_repeats_without_a_seam() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_lt(float(made.weave_wrap), float(made.weave_step) * 1.6, "the last column goes on in the first")
	assert_between(float(made.weave_up), 0.75, 0.99, "threads, in a normal map")
