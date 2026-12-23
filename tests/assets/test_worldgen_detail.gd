extends GutTest
## The parts of the terrain-detail comparison (#246, tools/worldgen/experiments/)
## that its measurements stand on: how water runs over a height map, and noise
## that is the same in every tile. The comparison itself is run by hand
## (docs/design/world-building.md, "Repeating the comparison"). It needs that
## chapter's virtual environment; without it these tests are pending.

const EXPERIMENTS := "res://tools/worldgen/experiments"
## A slope down to the sea in the west, with a wall across it that holds up
## the water, and high edges on the other sides.
const GROUND := """
import sys
sys.path.insert(0, sys.argv[1])
import numpy as np
import ground

rows, columns = np.mgrid[0:40, 0:60].astype(np.float32)
height = 0.5 * columns + 3.0 * np.abs(np.sin(rows / 6.0))
height[:, 20:22] += 6.0
height[0], height[-1], height[:, -1], height[:, 0] = 90.0, 90.0, 90.0, 0.0
ends = np.zeros(height.shape, bool)
ends[:, 0] = True
"""

var _python := ""


func before_all() -> void:
	_python = OS.get_environment("RPG_WORLDGEN_PYTHON")
	if _python.is_empty():
		_python = OS.get_environment("HOME").path_join(".cache/rpg-worldgen/venv/bin/python")


## Runs Python [param code] after GROUND and returns what it printed, or ""
## when the test is pending or the script failed.
func _run(code: String) -> String:
	if not FileAccess.file_exists(_python):
		pending("the comparison's virtual environment is not installed")
		return ""
	var output := []
	# -B: no __pycache__ in the project.
	var arguments := PackedStringArray(["-B", "-c", GROUND + code, ProjectSettings.globalize_path(EXPERIMENTS)])
	var exit_code := OS.execute(_python, arguments, output, true)
	assert_eq(exit_code, 0, "".join(output))
	return "".join(output).strip_edges() if exit_code == 0 else ""


func test_carving_drains_every_hollow_through_its_rim() -> void:
	var printed := _run("""
filled, _ = ground.flood(height, ends, False)
carved, _ = ground.flood(height, ends, True)
again, _ = ground.flood(carved, ends, False)
print(np.abs(again - carved).max() < 0.01, (filled - height).max() > 3.0, (filled >= height).all(), (carved - height).max() < 0.1)
""")
	if printed:
		assert_eq(printed, "True True True True",
				"carved ground has no hollows, filling fills them, and never cuts, and carving hardly fills")


func test_carving_never_cuts_below_the_lake_it_drains_to() -> void:
	var printed := _run("""
height[:] = 20.0
height[10:30, 10:30] = 5.0  # a hollow, whose only way out is a lake at 12 m
ends[:] = False
ends[:, 40:] = True
height[ends] = 12.0
height[0], height[-1], height[:, 0] = 90.0, 90.0, 90.0
carved, _ = ground.flood(height, ends, True)
print(carved[1:-1, 1:40].min() >= 12.0, carved[1:-1, 35].min() < 13.0)
""")
	if printed:
		assert_eq(printed, "True True", "the hollow is filled to the lake's level, and the rim cut down to it")


func test_all_water_reaches_an_end() -> void:
	var printed := _run("""
carved, _ = ground.flood(height, ends, True)
edge = ends.copy()
edge[0], edge[-1], edge[:, -1] = True, True, True
down, drained = ground.run_water(carved, edge)
print(int(drained[down < 0].sum()) == height.size, (down[~edge.ravel()] >= 0).all())
""")
	if printed:
		assert_eq(printed, "True True", "every pixel drains, and none of its water is lost or counted twice")


func test_slopes_are_brought_down_to_the_limit() -> void:
	var printed := _run("""
steepest = np.full(height.shape, 0.5, np.float32)
low = ground.limit_slope(height, 2.0, steepest)
print((low <= height).all(), np.abs(np.diff(low, axis=0)).max() < 1.001, np.abs(np.diff(low, axis=1)).max() < 1.001)
""")
	if printed:
		assert_eq(printed, "True True True")


func test_two_tiles_have_the_same_ground_where_they_overlap() -> void:
	var printed := _run("""
world = ground.coarse_world()
coarse, whole = world.height.astype(np.float32), ground.whole(ground.COARSE)
def tile(x0):
    area = ground.Area(x0, -1328.0, 128.0, 1.0)
    return ground.sample(coarse, whole, area) + ground.fine_noise(world, area, 32.0)
print(np.abs(tile(-1000.0)[:, 64:] - tile(-936.0)[:, :64]).max() < 0.001)
""")
	if printed:
		assert_eq(printed, "True")
