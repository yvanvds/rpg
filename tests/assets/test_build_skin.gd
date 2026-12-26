extends GutTest
## Tests for what tools/blender/build_skin.py is made of (#301), on a small tube of its own that is cut open
## along one side, never on the base body or its skin (#269). They need python3 with numpy, not Blender,
## and are skipped without.

const TOOLS := "res://tools/blender/"
const SCRATCH := "user://test_build_skin/"

## A tube along y, whose texture has its seam at the back (z < 0), as a body in a .glb. Prints how far
## apart the two sides of the seam are before and after matched(), in a picture that is lighter to the right;
## how much that changes the front; how much a picture that already agrees changes; and the
## slopes that slopes() finds of a relief that rises to the right by 0.1 a metre, seen from the front.
const SAMPLE := """
import json, sys
import numpy
sys.path.insert(0, %s)
import skin_surface

ROUND, HIGH, RADIUS, TALL, SIZE = 24, 12, 0.1, 0.6, 256
angle = numpy.linspace(-numpy.pi, numpy.pi, ROUND + 1)
points, normals, uv, faces = [], [], [], []
for j in range(HIGH + 1):
    for i, a in enumerate(angle):
        points.append((RADIUS * numpy.sin(a), TALL * j / HIGH, RADIUS * numpy.cos(a)))
        normals.append((numpy.sin(a), 0.0, numpy.cos(a)))
        uv.append((0.1 + 0.8 * i / ROUND, 0.9 - 0.8 * j / HIGH))
for i in (0, ROUND):
    for j in range(HIGH + 1):
        points[j * (ROUND + 1) + i] = (0.0, TALL * j / HIGH, -RADIUS)
        normals[j * (ROUND + 1) + i] = (0.0, 0.0, -1.0)
for j in range(HIGH):
    for i in range(ROUND):
        a = j * (ROUND + 1) + i
        faces += [(a, a + 1, a + ROUND + 2), (a, a + ROUND + 2, a + ROUND + 1)]

class Tube(skin_surface.Body):
    def __init__(self):
        pass

body = Tube()
body.take(numpy.array(points), numpy.array(normals), numpy.array(uv), numpy.array(faces))
pixels = skin_surface.Pixels(body, SIZE, 6)
picture = numpy.ones((SIZE, SIZE, 1)) * (0.4 + 0.2 * numpy.arange(SIZE) / SIZE)[None, :, None]
matched = pixels.matched(picture, 3.0)
row, left, right, middle = SIZE // 2, int(SIZE * 0.1) + 2, int(SIZE * 0.9) - 3, SIZE // 2
even = numpy.full((SIZE, SIZE, 1), 0.5)
slopes = pixels.image(pixels.slopes(0.1 * pixels.points[:, 0]))
print(json.dumps({
    "before": float(picture[row, right, 0] - picture[row, left, 0]),
    "after": float(matched[row, right, 0] - matched[row, left, 0]),
    "front": float(abs(matched[row, middle, 0] - picture[row, middle, 0])),
    "even": float(abs(pixels.matched(even, 3.0) - even).max()),
    "slope": [float(value) for value in slopes[row, middle]],
}))
"""


func after_all() -> void:
	OS.execute("rm", ["-rf", ProjectSettings.globalize_path(SCRATCH)])


func test_both_sides_of_a_seam_are_made_alike_and_slopes_follow_the_surface() -> void:
	if OS.execute("python3", ["-c", "import numpy"]) != 0:
		pending("python3 has no numpy")
		return
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	var script := SCRATCH.path_join("sample.py")
	var file := FileAccess.open(script, FileAccess.WRITE)
	file.store_string(SAMPLE % JSON.stringify(ProjectSettings.globalize_path(TOOLS)))
	file.close()
	var output := []
	# -B: no __pycache__ in the project.
	var code := OS.execute("python3", ["-B", ProjectSettings.globalize_path(script)], output, true)
	assert_eq(code, 0, output[0])
	if code != 0:
		return
	var found: Dictionary = JSON.parse_string(output[0].strip_edges().split("\n")[-1])
	assert_gt(found.before, 0.12, "a line down the back")
	# Two pixels from the seam: the picture itself goes on getting lighter there.
	assert_lt(absf(found.after), found.before / 5.0, "and none")
	assert_lt(found.front, 0.005, "what is far from the seam stays")
	assert_lt(found.even, 0.001, "as does what agreed")
	# The normal leans away from where it rises.
	assert_almost_eq(found.slope[0], -0.1, 0.02)
	assert_almost_eq(found.slope[1], 0.0, 0.02)
