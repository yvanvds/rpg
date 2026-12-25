extends GutTest
## Tests for tools/blender/build_base_body.py, on a small sample of its own, never on
## the base body: that is approved, so no test rebuilds it or measures it (#269).
## They need Blender, but not MPFB, and are skipped without Blender.

const RUN_SH := "res://tools/blender/run.sh"
const SCRATCH := "user://test_build_base_body/"
const TEETH := 6
## How far the lower teeth of the sample go down (metres).
const DROP := 0.01

## Two rows of balls for teeth, which overlap as the rows of a closed mouth do, and one
## for a tongue. The shape "open" moves the lower row and the tongue down and leaves the
## upper row. Prints what make_mouth() makes of it: how far each part's vertices go down,
## least and most, and how many triangles the teeth had and have.
const SAMPLE := """
import json, sys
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

across = [i * 0.0095 for i in range(%d)]
proxies = {"Teeth": balls("Teeth", [(x, -0.001, 0.003) for x in across] + [(x, 0.001, -0.003) for x in across]),
           "Tongue": balls("Tongue", [(0.02, 0.03, 0.0)])}
down = {name: numpy.zeros((len(obj.data.vertices), 3)) for name, obj in proxies.items()}
down["Teeth"][len(down["Teeth"]) // 2:, 2] = -%f
down["Tongue"][:, 2] = -%f
triangles = sum(len(polygon.vertices) - 2 for polygon in proxies["Teeth"].data.polygons)
shapes = {"open": {"proxies": down}}
mouth = tool.make_mouth(None, proxies, shapes)
parts = tool.islands(mouth.data)
drops = -shapes["open"]["proxies"]["Mouth"][:, 2]
tongue = parts[-1]
print("SAMPLE " + json.dumps({
    "parts": [[drops[parts == part].min(), drops[parts == part].max()] for part in sorted(set(parts.tolist()))],
    "whole": triangles,
    "kept": sum(len(p.vertices) - 2 for p in mouth.data.polygons if parts[p.vertices[0]] != tongue)}))
"""


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


## What [constant SAMPLE] prints, or an empty dictionary, with a failed test.
func _sample() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var path := SCRATCH.path_join("sample.py")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(SAMPLE % [JSON.stringify(ProjectSettings.globalize_path("res://tools/blender")), TEETH, DROP, DROP])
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
	if OS.get_name() == "Windows" or OS.execute("sh", PackedStringArray(["-c", "command -v \"${BLENDER:-blender}\""])) != 0:
		pending("Blender is not installed")
		return
	var made := _sample()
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
