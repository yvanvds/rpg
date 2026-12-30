extends GutTest
## Tests for tools/blender/build_base_body.py, on a small sample of its own, never on
## the base body: that is approved, so no test rebuilds it or measures it (#269).
## They need Blender, but not MPFB, and are skipped without Blender.

const RUN_SH := "res://tools/blender/run.sh"
const SCRATCH := "user://test_build_base_body/"
const TEETH := 6
## How far the lower teeth of the sample go down (metres).
const DROP := 0.01
## The head of the sample is a box with this many faces to a side, of a centimetre each;
## its mouth is a pit in the front, as wide as two faces and this deep.
const HEAD := 6
const PIT := 0.11

## Two rows of balls for teeth, which overlap as the rows of a closed mouth do, and one
## for a tongue. The shape "open" moves the lower row and the tongue down and leaves the
## upper row. The head has the inside of its mouth in a piece of the UV map of its own, and
## in "open" every point of it moves by its own amount. Prints what make_mouth() makes of
## it: how far each part's vertices go down, least and most, how many triangles the teeth
## had and have, how far forward the teeth came, at the bite and at the roots, and the lining.
const SAMPLE := """
import json, sys, types
import bpy, numpy
sys.path.insert(0, %s)
import build_base_body as tool

bpy.ops.wm.read_homefile(use_empty=True)
tool.asset_path = lambda relative: relative
tool.load_rgba = lambda path, size=None: numpy.ones((4, 4, 4), dtype=numpy.float32)

def balls(name, centres):
    vertices, faces = [], []
    for centre in centres:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=12, radius=0.005, location=(0, 0, 0))
        ball = bpy.context.object.data
        first = len(vertices)
        vertices += [tuple(v.co[i] + centre[i] for i in range(3)) for v in ball.vertices]
        faces += [[first + v for v in polygon.vertices] for polygon in ball.polygons]
        bpy.data.objects.remove(bpy.context.object)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.uv_layers.new(name="UVMap")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj

def head():
    # The front, with a hole of two by two faces, and the pit behind it.
    size, vertices, index, faces, inside = %d, [], {}, [], []
    def at(x, y, z):
        key = (round(x, 5), round(y, 5), round(z, 5))
        if key not in index:
            index[key] = len(vertices)
            vertices.append(key)
        return index[key]
    step, half = 0.01, size * 0.01 / 2
    for i in range(size):
        for k in range(size):
            x, z = i * step - half, k * step - half
            if abs(x + step / 2) > step or abs(z + step / 2) > step:
                faces.append([at(x, -0.02, z), at(x + step, -0.02, z), at(x + step, -0.02, z + step), at(x, -0.02, z + step)])
                inside.append(False)
    ring = [(-step, -step), (0, -step), (step, -step), (step, 0), (step, step), (0, step), (-step, step), (-step, 0)]
    deep = int(round(%f / step))
    for j in range(deep):
        for (x, z), (u, v) in zip(ring, ring[1:] + ring[:1]):
            y = -0.02 + j * step
            faces.append([at(x, y, z), at(u, y, v), at(u, y + step, v), at(x, y + step, z)])
            inside.append(True)
    mesh = bpy.data.meshes.new("Head")
    mesh.from_pydata(vertices, [], faces)
    layer = mesh.uv_layers.new(name="UVMap")
    for polygon in mesh.polygons:
        for loop in polygon.loop_indices:
            x, y, z = vertices[mesh.loops[loop].vertex_index]
            layer.data[loop].uv = (x * 5 + (3 if inside[polygon.index] else 0), z * 5 + y)
    mesh.attributes.new("source_index", "INT", "POINT").data.foreach_set("value", list(range(len(vertices)))[::-1])
    return mesh, numpy.array(vertices)

across = [i * 0.0095 for i in range(%d)]
proxies = {"Teeth": balls("Teeth", [(x, -0.001, 0.003) for x in across] + [(x, 0.001, -0.003) for x in across]),
           "Tongue": balls("Tongue", [(0.02, 0.03, 0.0)])}
down = {name: numpy.zeros((len(obj.data.vertices), 3)) for name, obj in proxies.items()}
down["Teeth"][len(down["Teeth"]) // 2:, 2] = -%f
down["Tongue"][:, 2] = -%f
triangles = sum(len(polygon.vertices) - 2 for polygon in proxies["Teeth"].data.polygons)
body, skin = head()
stirred = numpy.arange(len(skin) * 3).reshape(-1, 3) * 1e-6
shapes = {"open": {"group": "expression", "proxies": down, "body": stirred}}
mouth = tool.make_mouth(None, proxies, shapes, body)
parts = tool.islands(mouth.data)
moves = shapes["open"]["proxies"]["Mouth"]
drops = -moves[:, 2]
points = tool.coords(mouth.data)
light = numpy.array([c.color[0] for c in mouth.data.color_attributes["Color"].data])
# The pit is open at the back, so the lining is one part, the last.
lining = parts == parts[-1]
tongue = parts[~lining][-1]
near = numpy.sqrt(((points[lining][:, None] - skin[None]) ** 2).sum(axis=2))
depth = skin[near.argmin(axis=1)][:, 1] + 0.02
teeth = numpy.array([(0.0, 0.0, 0.001), (0.0, 0.0, 0.012), (0.0, 0.0, -0.012), (0.0, 0.0, 0.03), (0.0, 0.0, -0.03)])
face_to_face = numpy.array([(0.0, 0.0, 0.0), (0.0, 0.05, 0.0)])
down_by = lambda metres: numpy.array([(0.0, 0.0, -metres), (0.0, 0.0, 1.0)])
# A flat ear on the right of the head, three centimetres from front to back, that joins the head in front (#384).
flat = numpy.array([(0.07, y * 0.005, z * 0.01) for y in range(7) for z in range(7)])
ear = {"points": flat, "side": 1.0, "indices": numpy.arange(len(flat)), "distance": flat[:, 1], "root_middle": numpy.array([0.07, 0.0, 0.03])}
turned = numpy.zeros_like(flat)
tool.turned_ears(types.SimpleNamespace(ears=[ear]), turned, tool.EAR_WING)
lifted = numpy.zeros_like(flat)
tool.sculpt_ear_lift(types.SimpleNamespace(ears=[ear]), lifted)
# The fold inside the upper lip, a point lower on that lip, one on the skin before it, and one that is not the body's (#345).
lip = numpy.array([(0.0, -0.153, 1.618), (0.0, -0.153, 1.618), (0.0, -0.153, 1.608), (0.0, -0.164, 1.618), (0.0, -0.153, 1.618)])
opened = numpy.array([(0.0, 0.002, -0.0075), (0.0, -0.001, 0.0003)] + [(0.0, 0.002, -0.0075)] * 3)
tool.keep_lip_fold(lip, numpy.array([True] * 4 + [False]), opened)
# A head from the side: the chin, the throat behind it, the back of the jaw, the nape, a cheek and an ear, and a chest
# in front of it all that isn't the head's (#402).
profile = numpy.array([(0, -0.15, 1.55), (0, -0.08, 1.54), (0, -0.06, 1.59), (0, 0.04, 1.60), (0, -0.15, 1.60),
                       (0, 0.04, 1.65), (0.07, -0.06, 1.62), (0, -0.30, 1.30)])
of_head = numpy.array([True] * 7 + [False])
print("SAMPLE " + json.dumps({
    "under_jaw": tool.under_jaw(profile, of_head, numpy.arange(8) == 6)[:7].tolist(),
    "lip_fold": opened[:, 2].tolist(),
    "ear_root": float(numpy.abs(turned[flat[:, 1] == 0.0]).max()),
    "ear_out": [float(row) for row in turned.reshape(7, 7, 3)[:, :, 0].min(axis=1)],
    "ear_height": float(numpy.ptp((flat + turned)[-7:, 2])),
    "ear_lift": [float(lifted[:7, 2].max()), float(lifted[-7:, 2].min())],
    "parts": [[drops[parts == part].min(), drops[parts == part].max()] for part in sorted(set(parts[~lining].tolist()))],
    "forward": (teeth - tool.bring_forward(teeth, 0.0))[:, 1].tolist(),
    "follow": tool.follow_lips(face_to_face, down_by(0.008), face_to_face, down_by(0.005), 0.0).tolist(),
    "heights": tool.bring_forward(teeth, 0.0)[:, 2].tolist(),
    "lining_off": float(near.min(axis=1).max()),
    "lining_in_pit": float(numpy.abs(points[lining][depth > 0.001][:, [0, 2]]).max()),
    "lining_depth": float(depth.max()),
    "lining_moves": float(numpy.abs(moves[lining] - stirred[::-1][near.argmin(axis=1)]).max()),
    "lining_light": [float(light[lining][depth < 0.001].min()), float(light[lining][depth > 0.001].max())],
    "whole": triangles,
    "kept": sum(len(p.vertices) - 2 for p in mouth.data.polygons if not lining[p.vertices[0]] and parts[p.vertices[0]] != tongue)}))
"""


var _result := {}
var _ran := false


## What [method _sample] gives, made once for all the tests. Empty, with the test pending,
## without Blender.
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


## What [constant SAMPLE] prints, or an empty dictionary, with a failed test.
func _sample() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var path := SCRATCH.path_join("sample.py")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(SAMPLE % [JSON.stringify(ProjectSettings.globalize_path("res://tools/blender")), HEAD, PIT, TEETH, DROP, DROP])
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


func test_no_tooth_stretches_as_the_jaw_goes_down() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_lt(float(made.kept), 0.6 * float(made.whole), "the teeth lose triangles, which is when it went wrong (#331)")
	assert_eq(made.parts.size(), 2 * TEETH + 1, "each tooth, and the tongue, is still a part of its own")
	var still := 0
	var lowered := 0
	for part: Array in made.parts:
		assert_almost_eq(float(part[0]), float(part[1]), 1e-6, "a tooth moves as a whole")
		still += int(is_zero_approx(part[1]))
		lowered += int(is_equal_approx(part[0], DROP))
	assert_eq(still, TEETH, "the upper row stays with the skull")
	assert_eq(lowered, TEETH + 1, "the lower row and the tongue go with the jaw")


func test_the_teeth_stand_behind_the_lips_and_lean_out_from_the_gums() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gt(float(made.forward[0]), 0.0, "where the rows meet they come forward (#341)")
	assert_lt(float(made.forward[1]), float(made.forward[0]), "and less at the gums, where the lips are closer")
	assert_almost_eq(float(made.forward[2]), float(made.forward[1]), 1e-6, "above as below")
	for i in 4:
		assert_almost_eq(float(made.heights[i]), [0.001, 0.012, -0.012, 0.03][i], 1e-6, "none goes up or down")
	assert_gt(float(made.heights[4]), -0.025, "but the roots of the lower gum, which came through a short chin")


func test_the_teeth_go_with_the_lips_when_a_slider_moves_them() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_almost_eq(float(made.follow[2]), 0.003, 1e-6, "MPFB's fit put them that much too low, through the lower lip (#341)")


func test_the_mouth_has_a_dark_lining_that_moves_as_the_skin_does() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_between(float(made.lining_off), 0.0001, 0.001, "just in front of the skin (#341)")
	assert_lt(float(made.lining_in_pit), 0.01, "on the side of the mouth, not in the flesh")
	assert_between(float(made.lining_depth), 0.02, PIT - 0.001, "only behind the lips, not down to the throat")
	assert_almost_eq(float(made.lining_moves), 0.0, 1e-7, "each point moves as its point of the skin")
	assert_almost_eq(float(made.lining_light[0]), 1.0, 0.01, "at the edge of the lips it is as light as the gums")
	assert_lt(float(made.lining_light[1]), 0.3, "and dark behind them")


func test_the_inside_of_the_upper_lip_does_not_come_down_as_the_mouth_opens() -> void:
	var made := _made()
	if made.is_empty():
		return
	var down: Array = [0.0, 0.0003, -0.0075, -0.0075, -0.0075]
	for i in down.size():
		assert_almost_eq(float(made.lip_fold[i]), float(down[i]), 1e-9,
				"the fold stays, or goes up; the lip's edge, the skin before it and the teeth's helper move as they did (#345)")


## A goblin's ear (#384): it stays where it joins the head, and its back edge goes out to the side and comes to a point.
func test_a_turned_out_ear_keeps_its_root_and_ends_in_a_point() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_almost_eq(float(made.ear_root), 0.0, 1e-9)
	for i in range(1, made.ear_out.size()):
		assert_gt(float(made.ear_out[i]), float(made.ear_out[i - 1]), "further out, the further back it was")
	assert_gt(float(made.ear_out[-1]), 0.1)
	assert_lt(float(made.ear_height), 0.02, "a point, of an ear 6 cm high")
	assert_almost_eq(float(made.ear_lift[0]), 0.0, 1e-9)
	assert_gt(float(made.ear_lift[1]), 0.05, "the tips go up")


## The throat hangs on the head bone, but a helm that hides the head leaves it (#402).
func test_what_lies_under_the_jaw_is_the_neck() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_eq(made.under_jaw, [true, true, true, true, false, false, false],
			"the chin's underside, the throat, under the jaw and the nape; not the cheek, the back of the head or the ear")
