extends GutTest
## Tests for tools/blender/build_underwear_sets.py (#300), on small samples of their own, never on a piece that the game
## has (#269). They need Blender, but not MPFB, and are skipped without Blender.

const RUN_SH := "res://tools/blender/run.sh"
const SCRATCH := "user://test_build_underwear_sets/"

## A round trunk of 30 cm across instead of a body: a tube of cloth round it, open and closed, straps over nothing, what is
## wound, the knitting, a button, the armhole's line and how a loose top gets its reach.
const SAMPLE := """
import json, math, os, sys, types
import bmesh, bpy, numpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, %s)
import build_underwear as sewing
import build_underwear_sets as tool
import fit_gear

bpy.ops.wm.read_homefile(use_empty=True)
work = bmesh.new()
bmesh.ops.create_cone(work, cap_ends=False, segments=64, radius1=0.15, radius2=0.15, depth=2.0)
bmesh.ops.translate(work, verts=work.verts, vec=(0.0, -0.045, 1.0))
work.normal_update()
dummy = types.SimpleNamespace(smooth=BVHTree.FromBMesh(work), joint={"spine_01": numpy.array([0.0, 0.0, 1.04]),
    "spine_03": numpy.array([0.0, 0.0, 1.2]), "pelvis": numpy.array([0.0, 0.0, 0.95])})
level = lambda z: {"front": z, "side": z, "back": z}

def tube(opening):
    cloth = sewing.tube_sheet(dummy, level(1.3), level(1.1), (40, 6), opening, (0.8, 0.3), [10, 30], lambda _z: 0.004)
    away = [math.hypot(v.co.x, v.co.y + 0.045) for v in cloth.verts]
    return {"edges": len({v for v in cloth.verts if v.is_boundary}), "parts": len(tool.islands(cloth)), "near": min(away), "far": max(away),
            "gap": min(v.co.x for v in cloth.verts if v.co.x > 1e-5 and v.co.y < -0.1), "seams": sum(e.seam for e in cloth.edges)}

dense = sewing.tube_sheet(dummy, level(1.3), level(1.1), (300, 12), None, (0.0, 0.0), [])
bmesh.ops.triangulate(dense, faces=dense.faces)
before = len(dense.verts)
sewing.coarser(dense, 0.012)
length = [e.calc_length() for e in dense.edges]

two = tool.together(sewing.tube_sheet(dummy, level(1.3), level(1.2), (20, 2), None, (0.0, 0.0), []),
                    sewing.tube_sheet(dummy, level(1.1), level(1.0), (20, 2), None, (0.0, 0.0), []))

angle = numpy.linspace(-3.1, 3.1, 200)
ring = numpy.stack([0.15 * numpy.sin(angle), -0.045 - 0.15 * numpy.cos(angle), 1.2 + 0.0 * angle], axis=-1)[None]
share, folds = tool.wound(ring, -0.045, 1.1, 0.05, 8)
seam = numpy.stack([[0.15 * math.sin(a), -0.045 - 0.15 * math.cos(a), 1.2] for a in (math.pi - 1e-6, -math.pi + 1e-6)])[None]
meets, meeting = tool.wound(seam, -0.045, 1.1, 0.05, 8)

path = os.path.join(%s, "knit.webp")
tool.write_knit(path)
image = bpy.data.images.load(path)
image.colorspace_settings.name = "Non-Color"
knit = fit_gear.image_pixels(image)[..., :3]
# How much the picture changes over a groove between two stitches, which is two points wide: the most of all, and where it repeats.
grooves = lambda image: numpy.abs(image[:, 2:] - image[:, :-2]).mean(axis=(0, 2)).max()
wrap = lambda image: numpy.abs(image[:, 0] - image[:, -1]).mean()
turned = knit.transpose(1, 0, 2)

flat = types.SimpleNamespace(at=lambda x, up, out: Vector((x, -out, up)))
work = bmesh.new()
work.loops.layers.uv.new("UVMap")
tool.button(work, flat, (0.0, 0.0), numpy.array([0.3, 0.4]), 0.8)
knob = tool.sewing.to_object(work, "button")
at = sewing.body_build.coords(knob.data)
uv = numpy.array([loop.uv for loop in knob.data.uv_layers.active.data]) * 0.8 - [0.3, 0.4]

piece = bpy.data.objects.new("piece", bpy.data.meshes.new("piece"))
piece.data.from_pydata([(0.0, 0.0, z) for z in (1.0, 1.05, 1.1, 1.3)], [], [])
rig = types.SimpleNamespace(data=types.SimpleNamespace(bones={"spine_01": types.SimpleNamespace(head_local=Vector((0.0, 0.0, 1.04)))}))
reach = fit_gear.loose_reach(piece, rig, 0.03)[:, 0]

print("SAMPLE " + json.dumps({
    "open": tube((0.01, 0.01)), "closed": tube(None), "dense": [before, len(dense.verts)], "edges": [min(length), max(length)],
    "level": [min(v.co.z for v in dense.verts), max(v.co.z for v in dense.verts)], "together": len(tool.islands(two)),
    "share": [float(share.min()), float(share.max())], "folds": float(numpy.abs(folds).max()),
    "meets": float(abs(meets[0, 0] - meets[0, 1])), "meeting": float(abs(meeting[0, 0] - meeting[0, 1])),
    "knit": [[float(wrap(side)), float(grooves(side))] for side in (knit, turned)], "knit_up": float(knit[..., 2].mean()),
    "button": [float(numpy.ptp(at[:, 0])), float(numpy.ptp(at[:, 1]))], "button_uv": [float(uv.min()), float(uv.max())],
    "hole": [tool.armhole_line(Vector((x, 0.0, z))) for x, z in ((0.1, 1.45), (0.2, 1.42), (0.2, 1.25))],
    "neck": [tool.neck_line(tool.SHIRT_NECK)(Vector((0.0, y, z))) for y, z in ((-0.1, 1.45), (-0.1, 1.30), (0.1, 1.42))],
    "reach": reach.tolist(), "calm": fit_gear.UNDER_CALM_REACH, "zones": len(fit_gear.zone_names()), "tucked": tool.TUCKED_ZONE,
    "made": sorted(tool.MAKERS) == sorted(tool.PIECES)}))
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


func test_a_tube_of_cloth_goes_round_the_trunk() -> void:
	var made := _made()
	if made.is_empty():
		return
	for tube: Dictionary in [made.open, made.closed]:
		assert_eq(int(tube.parts), 1, "one piece of cloth")
		assert_between(float(tube.near), 0.1525, 0.156, "4 mm off a trunk of 15 cm")
		assert_between(float(tube.far), 0.1525, 0.156)
		assert_eq(int(tube.seams), 2 * 6, "sewn at both sides")
	assert_almost_eq(float(made.open.gap), 0.01, 0.0005, "open at the front, 1 cm from the middle")
	assert_eq(int(made.open.edges), 2 * 41 + 2 * 5, "its edges run round the opening too")
	assert_eq(int(made.closed.edges), 2 * 40, "and only above and below when it is closed")
	assert_eq(int(made.together), 2, "two parts laid together stay two")


func test_a_dense_cloth_is_thinned_evenly() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_lt(float(made.dense[1]), float(made.dense[0]) * 0.5, "points of 3 mm apart become far fewer")
	assert_gte(float(made.edges[0]), 0.012, "none is left shorter")
	assert_lt(float(made.edges[1]), 0.045, "and no large face takes the place of a row")
	assert_between(float(made.level[0]), 1.095, 1.115, "it still ends where it did")
	assert_between(float(made.level[1]), 1.285, 1.305)


func test_a_cloth_that_is_wound_goes_on_behind_the_back() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_between(float(made.share[0]), 0.0, 0.1, "from the edge of a turn")
	assert_between(float(made.share[1]), 0.9, 1.0, "to the next one")
	assert_lt(float(made.meets), 0.001, "the turns meet where the angle starts again")
	assert_lt(float(made.meeting), 0.001, "and their folds")
	assert_between(float(made.folds), 0.2, 3.0)


func test_the_knitting_repeats_without_a_seam() -> void:
	var made := _made()
	if made.is_empty():
		return
	for side: Array in made.knit:
		assert_lt(float(side[0]), float(side[1]) * 1.1, "no more than from one stitch to the next, also where it repeats")
	assert_between(float(made.knit_up), 0.7, 0.99, "stitches, in a normal map")


func test_a_button_is_small_and_shows_its_strip_of_the_textures() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_between(float(made.button[0]), 0.010, 0.0125, "wide")
	assert_between(float(made.button[1]), 0.002, 0.004, "thick")
	assert_between(float(made.button_uv[0]), 0.0, 0.005)
	assert_between(float(made.button_uv[1]), 0.010, 0.02)


func test_a_shirt_has_a_neck_and_armholes() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gt(float(made.hole[0]), 0.0, "there is cloth on the shoulder, beside the neck")
	assert_lt(float(made.hole[1]), 0.0, "none where the arm is")
	assert_gt(float(made.hole[2]), 0.0, "and there is under the arm")
	assert_lt(float(made.neck[0]), 0.0, "none at the throat")
	assert_gt(float(made.neck[1]), 0.0, "there is on the chest")
	assert_gt(float(made.neck[2]), 0.0, "and higher up on the back")


func test_a_loose_top_hangs_free_over_the_waist_only() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_almost_eq(float(made.reach[0]), float(made.calm), 0.00001, "tucked in, it follows the skin")
	assert_almost_eq(float(made.reach[1]), float(made.calm), 0.00001)
	assert_between(float(made.reach[2]), float(made.calm) + 0.001, 0.0299, "more and more")
	assert_almost_eq(float(made.reach[3]), 0.03, 0.00001, "to its own reach on the chest")


func test_what_is_tucked_in_has_a_zone_of_its_own() -> void:
	var made := _made()
	if made.is_empty():
		return
	assert_gte(int(made.tucked), int(made.zones), "after the body's own")
	assert_eq(int(made.tucked), CharacterGear.TUCKED_ZONE, "the one the game hides")
	assert_true(made.made, "every piece has something that makes it")
