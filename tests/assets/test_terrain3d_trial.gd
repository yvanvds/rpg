extends GutTest
## The world the Terrain3D trial measures with (#247, tools/trials/terrain3d/):
## its regions fit together, at both vertex spacings, and hold what Terrain3D
## expects. The trial itself is run by hand (docs/design/world-building.md,
## "Repeating the trial"): it needs the addon, which is not in the repo, and a
## GPU. Without numpy these tests are pending.

const TRIAL := "res://tools/trials/terrain3d"
## Prints one line of JSON. No double quotes in it: OS.execute() puts it between
## those in a shell command.
const CODE := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np
import make_world as m

out = sys.argv[2]
m.load_coarse()
west, east = [m.heights((x0 + np.arange(64.0)) * 2.0, -300.0 + np.arange(64.0) * 2.0, 2.0) for x0 in (-450, -418)]
fine = m.heights(-900.0 + np.arange(128.0), -300.0 + np.arange(128.0), 1.0)
sea_kept = m.region((-16, -16, 256, 2.0, out))
coast_kept = m.region((-5, 8, 256, 2.0, out))
data = open(os.path.join(out, '-5_8.raw'), 'rb').read()
plane = 256 * 256 * 4
height, control = np.frombuffer(data[:plane], '<f4'), np.frombuffer(data[plane:2 * plane], '<u4')
base = control >> 27 & 0x1F
print(json.dumps({
    'tiles_differ_m': float(np.abs(west[:, 32:] - east[:, :32]).max()),
    'spacings_differ_m': float(np.abs(west - fine[::2, ::2]).max()),
    'sea_kept': sea_kept, 'coast_kept': coast_kept, 'bytes': len(data), 'plane': plane,
    'lowest_m': float(height.min()), 'highest_m': float(height.max()),
    'textures': sorted(m.TEXTURES[i] for i in set(base.tolist())),
    'under_water': sorted(m.TEXTURES[i] for i in set(base[height < 0].tolist())),
    'flags': int((control & 0x7).max()),
}))
"""

var _found := {}


func before_all() -> void:
	if OS.execute("python3", ["-c", "import numpy"]) != 0:
		return
	var out := ProjectSettings.globalize_path("user://test_terrain3d_trial")
	DirAccess.make_dir_recursive_absolute(out)
	var output := []
	# -B: no __pycache__ in the project.
	var code := OS.execute("python3", ["-B", "-c", CODE, ProjectSettings.globalize_path(TRIAL), out], output, true)
	assert_eq(code, 0, "".join(output))
	if code == 0:
		_found = JSON.parse_string("".join(output))
	for file in DirAccess.get_files_at(out):
		DirAccess.remove_absolute(out.path_join(file))
	DirAccess.remove_absolute(out)


func before_each() -> void:
	if _found.is_empty():
		pending("needs python3 with numpy")


func test_regions_made_apart_have_the_same_ground_where_they_meet() -> void:
	if _found:
		assert_lt(_found.tiles_differ_m, 0.001)


func test_the_ground_at_1_m_is_that_at_2_m_with_small_bumps_added() -> void:
	if _found:
		assert_lt(_found.spacings_differ_m, 0.25)


func test_a_region_of_deep_sea_is_left_out() -> void:
	if _found:
		assert_false(_found.sea_kept, "the corner of the world")
		assert_true(_found.coast_kept, "the shore of the south bay")


func test_a_region_holds_three_maps_that_terrain3d_can_read() -> void:
	if _found:
		assert_eq(_found.bytes, 3.0 * _found.plane, "heights, control and colour, 4 bytes a vertex each")
		assert_lt(_found.lowest_m, 0.0)
		assert_gt(_found.highest_m, 0.0)
		assert_has(_found.textures, "grass")
		assert_eq(_found.under_water, ["sand"], "nothing grows in the sea")
		assert_eq(_found.flags, 0.0, "no holes, no painted navigation, and no autoshader")
