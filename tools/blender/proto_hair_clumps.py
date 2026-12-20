"""Option B of the hair prototypes (#179): hairstyles sculpted from clumps
along guide curves over the base body's head, above a scalp cap. No AI model
and no GPU: each style is a data file.

    tools/blender/run.sh tools/blender/proto_hair_clumps.py --out DIR [--only ID]... [--styles DIR]

A style (proto_hair_styles/<id>.json; its "hairline" is proto_hair.py's) has
"layers" and "braids". A curve is a list of points, each either on the head,

    [azimuth, elevation, lift]     degrees from the cranium's middle, and
                                   centimetres off the skin

or hanging free of it,

    ["p", x, y, z]                 centimetres from the cranium's middle: x to
                                   the character's left, y to the back, z up

A layer is a sheet of clumps between neighbouring "guides" (curves with the
same number of points):

    clumps       how many, spread evenly from the first guide to the last
    width        [root, middle, tip], cm; every clump narrows to a point
    thickness    cm, at the middle
    twist        degrees a clump turns about itself, root to tip, at most
    jitter       cm a clump strays from its place, at its tip, at most
    wave         [cm, waves along the clump]
    length       [shortest, longest], the share of the curve a clump follows
    flick        cm the tips turn outwards
    mirror       also the layer's mirror image, with clumps of its own
    shade        how dark its roots are painted (1: not at all)

A braid is one plait of three strands along a "path": "width" and "depth" of
the plait and "strand" (the strands' thickness), cm, at its [start, end],
"turns" (crossings), "tie" (the share of the path where it is tied) and
"tail" (the clumps of its loose end).

Every clump is kept off the body's skin. The same file always gives the same
mesh: the jitter comes from the style's "seed".
"""

import argparse
import math
import os
import sys

import bpy
import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import fit_hair  # noqa: E402
import proto_hair  # noqa: E402

PROG = "proto_hair_clumps.py"
CM = 0.01
# A clump's cross-section, flattest way across (x) and out of the head (y),
# in halves of its width and thickness: a lock with two grooves, and how
# dark each point is painted.
SECTION = numpy.array([[-1.0, 0.0], [-0.72, 0.72], [-0.36, 0.52], [0.05, 1.0], [0.42, 0.62], [0.74, 0.78],
                       [1.0, 0.0], [0.0, -0.55]])
SECTION_SHADE = numpy.array([0.62, 0.95, 0.68, 1.0, 0.72, 0.95, 0.62, 0.4])
STRAND_SIDES = 8
# One ring of a clump about every RING_STEP metres, within RINGS.
RING_STEP = 0.018
RINGS = (8, 22)
# The least a clump's middle stays off the skin (metres), on top of a share
# of its thickness.
CLEAR = 0.003
# How far a clump's normals lean the way out of the head: the clumps are lit
# as one head of hair, and the shader's rim light stays on its outline
# instead of on every clump's edge.
LEAN = 0.55


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--out", metavar="DIR", required=True, help="where to write the prototypes; never assets/")
    parser.add_argument("--only", metavar="ID", action="append", default=[], help="build only this style (repeatable)")
    parser.add_argument("--styles", metavar="DIR", default=proto_hair.STYLES_DIR,
                        help="the styles' data files (default: %(default)s)")
    return parser.parse_args(argv)


def fail(message):
    sys.exit(f"{PROG}: {message}")


# --- Curves --------------------------------------------------------------------


def resolve(curve, body):
    """[curve]'s points as (n, 3) places (metres), (n,) lifts off the skin
    and (n,) 1 where a point lies on the head, 0 where it hangs free."""
    places, lifts, on_head = [], [], []
    for point in curve:
        if point[0] == "p":
            places.append(proto_hair.CENTRE + numpy.array(point[1:4], dtype=float) * CM)
            lifts.append(0.0)
            on_head.append(0.0)
        else:
            towards = proto_hair.direction(point[0], point[1])
            lift = (point[2] if len(point) > 2 else 0.5) * CM
            radius = proto_hair.skin_radius(body, [towards])[0]
            if numpy.isnan(radius):
                fail(f"the point {point} lies on no skin")
            places.append(proto_hair.CENTRE + towards * (radius + lift))
            lifts.append(lift)
            on_head.append(1.0)
    return numpy.array(places), numpy.array(lifts), numpy.array(on_head)


def spline(points, at):
    """The Catmull-Rom curve through [points] (n, k), at the parameters [at]
    (0..1)."""
    points = numpy.asarray(points, dtype=float)
    if points.ndim == 1:
        points = points[:, None]
    ends = numpy.concatenate([2 * points[:1] - points[1:2], points, 2 * points[-1:] - points[-2:-1]])
    where = numpy.clip(numpy.asarray(at), 0.0, 1.0) * (len(points) - 1)
    segment = numpy.minimum(where.astype(int), len(points) - 2)
    t = (where - segment)[:, None]
    a, b, c, d = (ends[segment + i] for i in range(4))
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3)


def even(points, count):
    """[count] points evenly spaced along [points]'s line."""
    steps = numpy.linalg.norm(numpy.diff(points, axis=0), axis=1)
    along = numpy.concatenate([[0.0], numpy.cumsum(steps)])
    wanted = numpy.linspace(0.0, along[-1], count)
    return numpy.stack([numpy.interp(wanted, along, points[:, i]) for i in range(points.shape[1])], axis=1)


def length_of(points):
    return float(numpy.linalg.norm(numpy.diff(points, axis=0), axis=1).sum())


def curve_line(places, lifts, on_head, body, reach=1.0):
    """The curve as a fine line: where it runs on the head, its height above
    the skin is the points' lifts', not the straight line's between them."""
    at = numpy.linspace(0.0, reach, 48)
    line = spline(places, at)
    lift = numpy.interp(at, numpy.linspace(0, 1, len(lifts)), lifts)
    head = numpy.interp(at, numpy.linspace(0, 1, len(on_head)), on_head)
    out = line - proto_hair.CENTRE
    unit = out / numpy.maximum(numpy.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    radius = proto_hair.skin_radius(body, unit)
    known = ~numpy.isnan(radius)
    placed = proto_hair.CENTRE + unit * (numpy.nan_to_num(radius) + lift)[:, None]
    share = numpy.where(known, numpy.clip(head, 0.0, 1.0) ** 2, 0.0)[:, None]
    return line * (1 - share) + placed * share


def keep_off(points, clear, body, rounds=4):
    """Moves [points] out until each lies [clear] (metres) off the skin, the
    moves eased along the line, and gives the skin's normal at each."""
    normal = None
    for _ in range(rounds):
        depth, _, normal, _ = fit_hair.signed_distance(body.tree, points)
        lack = numpy.maximum(clear - depth, 0.0)
        if lack.max() < 1e-4:
            break
        eased = lack.copy()
        for _ in range(2):
            padded = numpy.pad(eased, 1, mode="edge")
            eased = numpy.maximum(lack, (padded[:-2] + padded[2:]) / 2 * 0.9)
        points = points + normal * eased[:, None]
    return points, normal


def frames(points, outward):
    """Along a line: each point's direction, the way out (from [outward],
    eased along the line, square to it) and the way across."""
    tangent = numpy.gradient(points, axis=0)
    tangent /= numpy.maximum(numpy.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    out = outward.copy()
    for _ in range(3):
        padded = numpy.pad(out, ((1, 1), (0, 0)), mode="edge")
        out = (padded[:-2] + 2 * padded[1:-1] + padded[2:]) / 4
    out -= tangent * (out * tangent).sum(axis=1, keepdims=True)
    size = numpy.linalg.norm(out, axis=1, keepdims=True)
    for i in range(len(out)):  # Straight out of the skin: keep the last way.
        if size[i, 0] < 0.15 and i > 0:
            out[i] = out[i - 1] - tangent[i] * (out[i - 1] @ tangent[i])
    out /= numpy.maximum(numpy.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    return tangent, out, numpy.cross(tangent, out)


# --- Sweeping ------------------------------------------------------------------------


def sweep(points, out, across, width, thickness, section, section_shade, shade, place):
    """A closed tube along [points]: [section] scaled by half of [width] and
    [thickness] at each, painted [shade] (per point) times [section_shade];
    [place] (u, v) is where its strands start in the texture."""
    rings, sides = len(points), len(section)
    vertices = (points[:, None, :] + across[:, None, :] * (section[None, :, 0] * width[:, None] / 2)[..., None]
                + out[:, None, :] * (section[None, :, 1] * thickness[:, None] / 2)[..., None]).reshape(-1, 3)
    along = numpy.concatenate([[0.0], numpy.cumsum(numpy.linalg.norm(numpy.diff(points, axis=0), axis=1))])
    round_it = numpy.linalg.norm(numpy.diff(section, axis=0, append=section[:1]), axis=1)
    u = numpy.concatenate([[0.0], numpy.cumsum(round_it)]) * width.max() / 2 / proto_hair.TEXTURE_ACROSS
    v = along / proto_hair.TEXTURE_ALONG
    # The first side again at the end, so its UVs need not wrap.
    index = numpy.concatenate([numpy.arange(sides), [0]])
    grid = vertices.reshape(rings, sides, 3)[:, index].reshape(-1, 3)
    uv = numpy.stack(numpy.broadcast_arrays(place[0] + u[None, :], place[1] + v[:, None]), axis=-1).reshape(-1, 2)
    painted = (shade[:, None] * section_shade[index][None, :]).reshape(-1)
    # The section's own normals (it runs clockwise, seen along the line).
    edge = numpy.roll(section, -1, axis=0) - numpy.roll(section, 1, axis=0)
    facing = numpy.stack([-edge[:, 1], edge[:, 0]], axis=1)
    facing /= numpy.maximum(numpy.linalg.norm(facing, axis=1, keepdims=True), 1e-9)
    normals = across[:, None, :] * facing[None, :, :1] + out[:, None, :] * facing[None, :, 1:]
    lean = numpy.where(section[:, 1] > -0.1, LEAN, 0.0)[None, :, None]
    normals = normals * (1 - lean) + out[:, None, :] * lean
    normals /= numpy.maximum(numpy.linalg.norm(normals, axis=2, keepdims=True), 1e-9)
    normals = normals[:, index].reshape(-1, 3)
    faces = []
    for ring in range(rings - 1):
        for side in range(sides):
            a = ring * (sides + 1) + side
            faces.append((a, a + 1, a + sides + 2, a + sides + 1))
    for ring, turn in ((0, 1), (rings - 1, -1)):
        corners = [ring * (sides + 1) + side for side in range(sides)]
        faces.append(tuple(corners[::-turn]))
    return proto_hair.Piece(grid, faces, uv, painted, proto_hair.STRANDS, normals)


def profile(width, at):
    """A clump's width along it: [root, middle, tip], the middle at 45%,
    then rounding off to a point over the last quarter."""
    flat = numpy.interp(at, [0.0, 0.15, 0.45, 0.78, 1.0],
                        [width[0], (width[0] + width[1]) / 2, width[1], width[2], width[2] * 0.8])
    point = numpy.sqrt(numpy.clip(1.0 - (numpy.clip(at - 0.72, 0.0, None) / 0.285) ** 2, 0.0, 1.0))
    return flat * point


def clump(line, spec, rng, body, width_scale=1.0):
    """One clump along the fine [line], as [spec] (a layer) says."""
    length = length_of(line)
    rings = int(numpy.clip(length / RING_STEP, *RINGS))
    points = even(line, rings)
    at = numpy.linspace(0.0, 1.0, rings)
    width = profile(numpy.array(spec["width"], dtype=float) * CM * width_scale, at)
    thick = spec["thickness"] * CM * numpy.interp(at, [0, 0.15, 0.5, 0.85, 1], [0.45, 0.9, 1.0, 0.6, 0.1])
    _, _, normal, _ = fit_hair.signed_distance(body.tree, points)
    _, out, across = frames(points, normal)
    swing, waves = spec.get("wave", [0.0, 1.0])
    phase = rng.uniform(0, 2 * math.pi)
    grown = at ** 1.3
    stray = rng.uniform(-1, 1, 2) * spec.get("jitter", 0.0) * CM
    points = points + across * (stray[0] * grown + swing * CM * grown * numpy.sin(
        2 * math.pi * waves * at + phase))[:, None]
    points = points + out * (0.6 * abs(stray[1]) * grown + 0.5 * swing * CM * grown * numpy.cos(
        2 * math.pi * waves * at + phase) + spec.get("flick", 0.0) * CM * at ** 4 * rng.uniform(0.5, 1.2))[:, None]
    points, normal = keep_off(points, CLEAR + 0.35 * thick, body)
    _, out, across = frames(points, normal)
    turn = numpy.radians(rng.uniform(-1, 1) * spec.get("twist", 0.0)) * at
    cos, sin = numpy.cos(turn)[:, None], numpy.sin(turn)[:, None]
    out, across = out * cos + across * sin, across * cos - out * sin
    section = SECTION * (numpy.array([1.0 if rng.random() < 0.5 else -1.0, 1.0]))
    if section[0, 0] > 0:
        # A mirrored section turns the other way round: list it backwards.
        section, painted = section[::-1], SECTION_SHADE[::-1]
    else:
        painted = SECTION_SHADE
    shade = numpy.interp(at, [0, 0.25, 1], [spec.get("shade", 0.7), 1.0, 1.0]) * rng.uniform(0.84, 1.0)
    return sweep(points, out, across, width, thick, section, painted, shade, rng.uniform(0, 1, 2))


def layer_clumps(layer, rng, body):
    """Every clump of [layer], between its guides."""
    guides = [resolve(curve, body) for curve in layer["guides"]]
    if len({len(guide[0]) for guide in guides}) != 1:
        fail("a layer's guides must have the same number of points")
    count = layer["clumps"]
    pieces = []
    shortest, longest = layer.get("length", [0.92, 1.0])
    for mirrored in ([False, True] if layer.get("mirror") else [False]):
        for i in range(count):
            spot = (i + 0.5 + rng.uniform(-0.25, 0.25)) / count * (len(guides) - 1)
            first = min(int(spot), len(guides) - 2) if len(guides) > 1 else 0
            share = spot - first if len(guides) > 1 else 0.0
            a, b = guides[first], guides[min(first + 1, len(guides) - 1)]
            places, lifts, on_head = (p * (1 - share) + q * share for p, q in zip(a, b))
            if mirrored:
                places = places * [-1.0, 1.0, 1.0]
            lifts = lifts + rng.uniform(0, 0.35) * layer["thickness"] * CM
            line = curve_line(places, lifts, on_head, body, rng.uniform(shortest, longest))
            pieces.append(clump(line, layer, rng, body, rng.uniform(0.7, 1.3)))
    return pieces


# --- Braids ----------------------------------------------------------------------------


def braid(spec, rng, body):
    """A plait of three strands, its tie and its loose end."""
    places, lifts, on_head = resolve(spec["path"], body)
    path = curve_line(places, lifts, on_head, body)
    width, depth, strand = (numpy.array(spec[key], dtype=float) * CM for key in ("width", "depth", "strand"))
    tie = spec.get("tie", 0.85)
    fine = 14 * spec["turns"]
    points = even(path, int(fine / tie))
    points, normal = keep_off(points, numpy.interp(numpy.linspace(0, 1, len(points)), [0, 1],
                                                  depth / 2 + strand * 0.3) + CLEAR, body)
    points = even(points, len(points))
    _, _, normal, _ = fit_hair.signed_distance(body.tree, points)
    _, out, across = frames(points, normal)
    plaited = points[:fine], out[:fine], across[:fine]
    at = numpy.linspace(0.0, 1.0, fine)
    swell = numpy.interp(at, [0, 0.12, 0.8, 1], [0.8, 1.0, 0.95, 0.45])
    pieces = []
    angle = math.pi * spec["turns"] * at * 2 / 3
    ring = numpy.linspace(0, 2 * math.pi, STRAND_SIDES, endpoint=False)[::-1]
    grooves = 1.0 + 0.1 * numpy.cos(3 * ring)
    section = numpy.stack([numpy.cos(ring) * grooves, numpy.sin(ring) * grooves], axis=1)
    for k in range(3):
        turn = angle + 2 * math.pi * k / 3
        aside = numpy.sin(turn) * numpy.interp(at, [0, 1], width) / 2 * swell * 0.55
        over = numpy.sin(2 * turn) * numpy.interp(at, [0, 1], depth) / 2 * swell * 0.6
        line = plaited[0] + plaited[2] * aside[:, None] + plaited[1] * over[:, None]
        thick = numpy.interp(at, [0, 1], strand) * swell
        # In front, a strand swells; where it passes behind, it is squeezed and dark.
        front = numpy.clip(over / max(abs(over).max(), 1e-9), -1, 1)
        _, strand_out, strand_across = frames(line, plaited[1])
        pieces.append(sweep(line, strand_out, strand_across, thick * (1.12 + 0.2 * front),
                            thick * (0.95 + 0.15 * front), section, numpy.full(STRAND_SIDES, 1.0),
                            0.78 + 0.22 * front, rng.uniform(0, 1, 2)))
    end = plaited[0][-1], plaited[1][-1], plaited[2][-1]
    axis = plaited[0][-1] - plaited[0][-4]
    axis /= numpy.linalg.norm(axis)
    rolled = numpy.linspace(-0.011, 0.011, 5)
    band = end[0] + axis * rolled[:, None]
    round_band = numpy.stack([numpy.cos(ring), numpy.sin(ring)], axis=1)
    size = strand[1] * 1.15 * numpy.array([0.8, 1.06, 1.1, 1.06, 0.8])
    pieces.append(sweep(band, numpy.tile(end[1], (5, 1)), numpy.tile(end[2], (5, 1)), size * 1.1, size, round_band,
                        numpy.full(STRAND_SIDES, 1.0), numpy.full(5, 0.45), rng.uniform(0, 1, 2)))
    tail = spec["tail"]
    rest = points[fine - 1:]
    for i in range(tail["clumps"]):
        around = 2 * math.pi * i / tail["clumps"]
        spread = numpy.linspace(0, 1, len(rest)) ** 0.8 * tail["spread"] * CM * rng.uniform(0.5, 1.1)
        start = strand[1] * 0.22
        line = rest + (end[2] * math.cos(around) + end[1] * math.sin(around))[None, :] * (start + spread)[:, None]
        pieces.append(clump(line, tail, rng, body))
    return pieces


# --- Main --------------------------------------------------------------------------------


def build(style, out_dir, shade):
    bpy.ops.wm.read_homefile(use_empty=True)
    body = fit_hair.Body()
    rng = numpy.random.default_rng(style.get("seed", 0))
    parts = [proto_hair.scalp_cap(style, body)]
    count = 0
    for layer in style.get("layers", []):
        made = layer_clumps(layer, rng, body)
        parts += made
        count += len(made)
    for spec in style.get("braids", []):
        parts += braid(spec, rng, body)
    obj = proto_hair.build_object(style["id"], parts)
    triangles = proto_hair.write(out_dir, style, "B", obj, {proto_hair.STRANDS: ("strands.png", shade)},
                                 {"clumps": count})
    print(f"{PROG}: {style['id']}: {count} clumps, {len(style.get('braids', []))} braids, {triangles} triangles")


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    if out_dir.startswith(os.path.join(fit_hair.REPO, "assets") + os.sep):
        fail("a prototype never goes in assets/")
    known = sorted(name[:-5] for name in os.listdir(args.styles) if name.endswith(".json"))
    for style_id in args.only:
        if style_id not in known:
            fail(f"no style \"{style_id}\" in {args.styles} (expected one of {', '.join(known)})")
    styles = [proto_hair.load_style(os.path.join(args.styles, f"{style_id}.json"))
              for style_id in args.only or known]
    os.makedirs(out_dir, exist_ok=True)
    shade = proto_hair.strand_texture(os.path.join(out_dir, "strands.png"))
    for style in styles:
        build(style, out_dir, shade)


if __name__ == "__main__":
    main()
