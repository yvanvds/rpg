"""Option B of the hair prototypes (#179, improved in #202): hairstyles
sculpted from clumps along guide curves over the base body's head, above a
scalp cap. No AI model and no GPU: each style is a data file.

    tools/blender/run.sh tools/blender/proto_hair_clumps.py --out DIR [--only ID]... [--styles DIR]

A style (proto_hair_styles/<id>.json; its "hairline", "edge" and "whorl" are
proto_hair.py's) has "layers" and "braids". A curve is a list of points, each
either on the head,

    [azimuth, elevation, lift]     degrees from the cranium's middle, and
                                   centimetres off the skin

or hanging free of it,

    ["p", x, y, z]                 centimetres from the cranium's middle: x to
                                   the character's left, y to the back, z up

A layer is a sheet of clumps between neighbouring "guides" (curves with the
same number of points):

    clumps       how many, spread evenly from the first guide to the last
    width        [root, middle, tip], cm
    vary         the share its clumps' widths differ by (0.35)
    thickness    cm a clump arches out of the sheet, at the middle
    twist        degrees a clump turns about itself, root to tip, at most
    jitter       cm a clump strays from its place, at its tip, at most
    wave         [cm, waves along the clump]: it sways from side to side
    curl         [cm, turns, from]: it winds round its own line, the circle
                 growing to that radius, from that share of its length on
    gather       [clumps, share]: so many neighbours at a time lean together
                 towards their tips, by that share, and sway and curl alike:
                 bigger locks, with gaps between them, instead of a curtain
    start        [earliest, latest], the share of the curve where a clump
                 begins: roots spread over the scalp instead of in one row
    length       [shortest, longest], the share of the curve a clump follows
    flick        cm the tips turn outwards
    root, fray   cm over which a clump's strands begin at its root (1.5), and
                 the share of it over which they end at its tip (0.2)
    mirror       also the layer's mirror image, with clumps of its own
    shade        how dark its roots are painted (1: not at all)
    tone         how light the whole layer is painted (1)

Hair falls the way its guides run, from the root on, so the front's is a
matter of where its guides start and end:

    swept back   start on the hairline, run up and over the crown
    a fringe     start behind the hairline, on top of the head ([0, 62, 1]),
                 and come down forward over it, to end on the forehead
                 ([4, -5, 1.3]; seen from the front, a natural hairline is
                 near elevation 22 and the brows are near -15). Give each
                 guide its own end to shape the fringe
    to the side  start along the parting and run across the forehead to the
                 temple, round it and down ([-25, 60, 1], [10, 34, 2],
                 [48, 8, 2], ["p", 9, -5, -10])
    loose locks  a layer of a few narrow clumps from the temple down in
                 front of the ear

A lift of 1.5 to 3 cm where a guide crosses the hairline lets the hair stand
off the forehead and shade it, instead of lying on it.

A braid is one plait of three strands along a "path": "width" and "depth" of
the plait and "strand" (the strands' thickness), cm, at its [start, end],
"turns" (crossings), "tie" (the share of the path where it is tied) and
"tail" (a layer's fields for the clumps of its loose end, and its "spread").

Every clump is kept off the body's skin. The same file always gives the same
mesh: everything random comes from the style's "seed". Each style is written
at three levels of detail (LODS), made of the same clumps.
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
LAYER_FIELDS = {"_comment", "guides", "clumps", "width", "vary", "thickness", "twist", "jitter", "wave", "curl",
                "gather", "start", "length", "flick", "root", "fray", "mirror", "shade", "tone", "spread"}
# The levels of detail: "across" a clump's strips of faces (one less where
# it is narrower than NARROW metres, down to two), "step" the length
# (metres) and "turn" the bend (radians) one ring of it spans at most, "keep"
# one clump in so many ("wide": times wider), a braid's "sides" and rings per
# crossing, and how fine the scalp cap is.
LODS = (
    {"across": 4, "step": 0.030, "turn": 0.26, "keep": 1, "wide": 1.0, "sides": 7, "per_turn": 11, "cap": 4},
    {"across": 3, "step": 0.070, "turn": 0.80, "keep": 1, "wide": 1.05, "sides": 5, "per_turn": 5, "cap": 3},
    {"across": 2, "step": 0.100, "turn": 1.20, "keep": 2, "wide": 1.7, "sides": 4, "per_turn": 3, "cap": 3},
)
MOST_RINGS = 48
NARROW = 0.024
# A clump's line is worked out at this many points, and smoothed over SMOOTH
# metres so it bends instead of kinking.
FINE = 72
SMOOTH = 0.011
# The least a clump's middle stays off the skin (metres), on top of a share
# of its thickness.
CLEAR = 0.003
# How far a clump's normals lean the way out of the whole head of hair: the
# clumps are lit as one, and the shader's rim light stays on its outline
# instead of on every clump's edge.
LEAN = 0.6
# The axis the hair hangs round (metres, Blender's axes), which that way out
# points away from; below the cranium's middle it is level, so the light
# doesn't break where the hair leaves the head.
AXIS_Y = -0.035
# The scalp cap under the clumps, in their middle tone, so it doesn't show as
# dark gaps between them.
CAP_OCCLUSION = 0.74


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
    """The Catmull-Rom curve through [points] (n, k), at the
    parameters [at] (0..1)."""
    points = numpy.asarray(points, dtype=float)
    if points.ndim == 1:
        points = points[:, None]
    ends = numpy.concatenate([2 * points[:1] - points[1:2], points, 2 * points[-1:] - points[-2:-1]])
    where = numpy.clip(numpy.asarray(at), 0.0, 1.0) * (len(points) - 1)
    segment = numpy.minimum(where.astype(int), len(points) - 2)
    t = (where - segment)[:, None]
    a, b, c, d = (ends[segment + i] for i in range(4))
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3)


def arc(points):
    """How far along the line each of [points] lies."""
    return numpy.concatenate([[0.0], numpy.cumsum(numpy.linalg.norm(numpy.diff(points, axis=0), axis=1))])


def at_places(points, along, wanted):
    """The line's values at the distances [wanted] along it."""
    return numpy.stack([numpy.interp(wanted, along, points[:, i]) for i in range(points.shape[1])], axis=1)


def even(points, count):
    """[count] points evenly spaced along [points]'s line."""
    along = arc(points)
    return at_places(points, along, numpy.linspace(0.0, along[-1], count))


def smooth(points, over):
    """The evenly spaced [points] averaged over about [over] metres either
    way, less towards the ends, which stay where they are."""
    step = max(arc(points)[-1] / (len(points) - 1), 1e-9)
    index = numpy.arange(len(points))
    room = numpy.minimum(index, index[::-1])
    width = numpy.maximum(numpy.minimum(over / step, room / 2.0), 1e-3)
    weight = numpy.exp(-0.5 * ((index[None, :] - index[:, None]) / width[:, None]) ** 2)
    return (weight / weight.sum(axis=1, keepdims=True)) @ points


def curve_line(places, lifts, on_head, body, start=0.0, reach=1.0):
    """The curve as a fine line: where it runs on the head, its height above
    the skin is the points' lifts', not the straight line's between them."""
    at = numpy.linspace(start, reach, FINE)
    line = spline(places, at)
    knots = numpy.linspace(0, 1, len(lifts))
    lift = numpy.maximum(spline(lifts, at)[:, 0], 0.0)
    head = numpy.interp(at, knots, on_head)
    out = line - proto_hair.CENTRE
    unit = out / numpy.maximum(numpy.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    radius = proto_hair.skin_radius(body, unit)
    known = ~numpy.isnan(radius)
    placed = proto_hair.CENTRE + unit * (numpy.nan_to_num(radius) + lift)[:, None]
    share = numpy.clip(head, 0.0, 1.0)
    share = numpy.where(known, share * share * (3 - 2 * share), 0.0)[:, None]
    return smooth(even(line * (1 - share) + placed * share, FINE), SMOOTH)


def keep_off(points, clear, body, rounds=5):
    """Moves [points] out until each lies [clear] (metres) off the skin, the
    moves eased along the line."""
    index = numpy.arange(len(points))
    near = numpy.exp(-0.5 * ((index[None, :] - index[:, None]) / 4.0) ** 2)
    for _ in range(rounds):
        depth, _, normal, _ = fit_hair.signed_distance(body.tree, points)
        lack = numpy.maximum(clear - depth, 0.0)
        if lack.max() < 2e-4:
            break
        # The most any neighbour needs, less the further away it is.
        eased = (near * lack[None, :]).max(axis=1)
        towards = near @ (normal * lack[:, None])
        towards /= numpy.maximum(numpy.linalg.norm(towards, axis=1, keepdims=True), 1e-9)
        points = points + towards * eased[:, None]
    return points


def outward(points):
    """The way out of the whole head of hair at each of [points]."""
    out = points - [0.0, AXIS_Y, proto_hair.CENTRE[2]]
    out[:, 2] = numpy.where(out[:, 2] > 0, out[:, 2], out[:, 2] * 0.06)
    return out / numpy.maximum(numpy.linalg.norm(out, axis=1, keepdims=True), 1e-9)


def frames(points, out):
    """Along a line: each point's direction, the way out (from [out], square
    to the line, turning steadily) and the way across."""
    tangent = numpy.gradient(points, axis=0)
    tangent /= numpy.maximum(numpy.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    square = out - tangent * (out * tangent).sum(axis=1, keepdims=True)
    size = numpy.linalg.norm(square, axis=1)
    for i in range(1, len(square)):  # Straight out of the head: keep the last way.
        carried = square[i - 1] - tangent[i] * (square[i - 1] @ tangent[i])
        trust = min(size[i] / 0.5, 1.0)
        square[i] = square[i] * trust + carried * (1 - trust)
        square[i] /= max(numpy.linalg.norm(square[i]), 1e-9)
    square[0] /= max(numpy.linalg.norm(square[0]), 1e-9)
    return tangent, square, numpy.cross(tangent, square)


def rings_of(points, lod):
    """Where (metres along) a clump on the fine line [points] gets its rings:
    closer together where it bends."""
    along = arc(points)
    tangent = numpy.diff(points, axis=0)
    tangent /= numpy.maximum(numpy.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    bend = numpy.arccos(numpy.clip((tangent[1:] * tangent[:-1]).sum(axis=1), -1.0, 1.0))
    cost = numpy.diff(along) / lod["step"] + numpy.pad(bend, (1, 0)) / lod["turn"]
    total = numpy.concatenate([[0.0], numpy.cumsum(cost)])
    count = int(numpy.clip(math.ceil(total[-1]), 3, MOST_RINGS)) + 1
    return numpy.interp(numpy.linspace(0.0, total[-1], count), total, along)


# --- Sweeping ------------------------------------------------------------------------


def faces_of(rings, columns):
    """The faces between a tube's or a strip's [rings] of [columns] points."""
    return [(a, a + 1, a + columns + 1, a + columns)
            for ring in range(rings - 1) for a in range(ring * columns, (ring + 1) * columns - 1)]


def unit_rows(vectors):
    return vectors / numpy.maximum(numpy.linalg.norm(vectors, axis=-1, keepdims=True), 1e-9)


def tube(points, out, across, width, thickness, sides, grooves, shade, place):
    """A closed tube along [points], for braids and their ties: round, with
    [grooves] along it, painted [shade] (per point)."""
    turn = numpy.linspace(0, -2 * math.pi, sides + 1)  # The first side again at the end, so its UVs need not wrap.
    size = 1.0 + grooves * numpy.cos(3 * turn)
    x, y = numpy.cos(turn) * size, numpy.sin(turn) * size
    vertices = (points[:, None, :] + across[:, None, :] * (x[None, :] * width[:, None] / 2)[..., None]
                + out[:, None, :] * (y[None, :] * thickness[:, None] / 2)[..., None])
    normals = across[:, None, :] * numpy.cos(turn)[None, :, None] + out[:, None, :] * numpy.sin(turn)[None, :, None]
    u = place[0] - turn / (2 * math.pi) * 3.4 * width.max() / 2 / proto_hair.TEXTURE_ACROSS * 1.8
    v = place[1] + arc(points) / proto_hair.TEXTURE_ALONG
    uv = numpy.stack(numpy.broadcast_arrays(u[None, :], v[:, None]), axis=-1)
    return proto_hair.Piece(vertices.reshape(-1, 3), faces_of(len(points), sides + 1), uv.reshape(-1, 2),
                            numpy.repeat(shade, sides + 1), proto_hair.STRANDS, normals.reshape(-1, 3))


def profile(width, at):
    """A clump's width along it: [root, middle, tip], the middle at 45%,
    then narrowing over the last quarter, whose strands end one by one."""
    flat = numpy.interp(at, [0.0, 0.15, 0.45, 0.78, 1.0],
                        [width[0], (width[0] + width[1]) / 2, width[1], width[2], width[2] * 0.8])
    return flat * numpy.sqrt(numpy.clip(1.0 - 0.93 * (numpy.clip(at - 0.6, 0.0, None) / 0.4) ** 2.2, 0.0, 1.0))


class Clump:
    """One clump, worked out but not yet meshed: its fine line, its own
    random shape, and what its layer (or a braid's tail) says of it."""

    def __init__(self, line, spec, rng, shared, body):
        """[shared] is what its gathered neighbours have in common: the phase
        of their waves and curls."""
        self.spec = spec
        at = numpy.linspace(0.0, 1.0, FINE)
        vary = spec.get("vary", 0.35)
        self.width_scale = rng.uniform(1 - vary, 1 + vary)
        self.tone = spec.get("tone", 1.0) * rng.uniform(0.8, 1.06)
        self.place = rng.uniform(0, 1, 2)
        self.stretch = rng.uniform(0.75, 1.5)  # Finer or coarser strands.
        self.turn = math.radians(rng.uniform(-1, 1) * spec.get("twist", 0.0))
        # Its cross-section: an arch, off centre, with its own grooves.
        self.lobe = rng.uniform(-0.3, 0.3)
        self.grooves = rng.uniform(0.0, 0.34, 2), rng.uniform(-0.55, 0.55, 2)
        _, out, across = frames(line, outward(line))
        phase = shared["phase"] + rng.uniform(-0.5, 0.5)
        stray = rng.uniform(-1, 1, 2) * spec.get("jitter", 0.0) * CM
        bow = rng.uniform(-1, 1) * 0.5 * spec.get("jitter", 0.0) * CM
        sideways = stray[0] * at ** 1.5 + bow * numpy.sin(math.pi * at)
        off = 0.6 * abs(stray[1]) * at ** 1.5 + spec.get("flick", 0.0) * CM * at ** 4 * rng.uniform(0.4, 1.2)
        swing, waves = spec.get("wave", [0.0, 1.0])
        if swing:
            swing *= rng.uniform(0.7, 1.3) * CM
            angle = 2 * math.pi * waves * at * rng.uniform(0.9, 1.1) + phase
            grown = numpy.clip(at / 0.5, 0, 1) ** 1.3
            sideways = sideways + swing * grown * numpy.sin(angle)
            off = off + 0.4 * swing * grown * numpy.cos(angle)
        radius, turns, begin = (spec.get("curl", [0.0, 1.0, 0.0]) + [0.3])[:3]
        if radius:
            along = numpy.clip((at - begin) / (1 - begin), 0, 1)
            angle = shared["hand"] * 2 * math.pi * turns * along * rng.uniform(0.88, 1.12) + phase
            size = radius * CM * rng.uniform(0.75, 1.25) * numpy.clip(along / 0.35, 0, 1) ** 1.2 * (1 - 0.35 * along)
            sideways = sideways + size * (numpy.sin(angle) - math.sin(phase) * (1 - along))
            # Flatter than a spring, and outwards only: locks that dive into their
            # neighbours cut them off in straight lines.
            off = off + size * 0.5 * (1 + numpy.cos(angle))
        line = smooth(line + across * sideways[:, None] + out * off[:, None], SMOOTH * 0.7)
        self.line = keep_off(line, CLEAR + 0.3 * self.thickness(at), body)

    def thickness(self, at):
        """How far (metres) it arches out of the sheet: flat at the root, so no
        opening shows along a parting or the hairline."""
        return self.spec["thickness"] * CM * numpy.interp(at, [0, 0.05, 0.2, 0.5, 0.85, 1],
                                                          [0.08, 0.35, 0.85, 1.0, 0.65, 0.2])

    def mesh(self, lod):
        """The clump at [lod] (one of LODS): an arched strip, open below."""
        along = arc(self.line)
        wanted = rings_of(self.line, lod)
        points = at_places(self.line, along, wanted)
        length = along[-1]
        at = wanted / length
        _, out, across = frames(points, outward(points))
        angle = self.turn * at
        cos, sin = numpy.cos(angle)[:, None], numpy.sin(angle)[:, None]
        out, across = out * cos + across * sin, across * cos - out * sin
        width = profile(numpy.array(self.spec["width"], dtype=float) * CM * self.width_scale * lod["wide"], at)
        thick = self.thickness(at)
        strips = max(lod["across"] - (1 if width.max() < NARROW else 0), 2)
        x = numpy.linspace(-1.0, 1.0, strips + 1)
        bent = x + self.lobe * (1 - x * x)
        y = numpy.sqrt(numpy.clip(1 - bent * bent, 0, 1)) * 1.15 - 0.3
        cut = numpy.zeros(len(x))
        if strips > 2:
            for deep, where in zip(*self.grooves):
                cut += deep * numpy.exp(-((x - where) / 0.26) ** 2)
        y = y - cut
        painted = numpy.clip(1.0 - 0.9 * cut, 0.5, 1.0) * numpy.interp(numpy.abs(x), [0, 0.6, 1], [1.0, 0.98, 0.72])
        vertices = (points[:, None, :] + across[:, None, :] * (x[None, :] * width[:, None] / 2)[..., None]
                    + out[:, None, :] * (y[None, :] * thick[:, None] / 2)[..., None])
        slope = numpy.gradient(y, x)
        facing = unit_rows(numpy.stack([-slope * 0.8, numpy.ones(len(x))], axis=1))
        normals = across[:, None, :] * facing[None, :, :1] + out[:, None, :] * facing[None, :, 1:]
        head = unit_rows(outward(points) + 0.35 * out)
        normals = unit_rows(normals * (1 - LEAN) + head[:, None, :] * LEAN)
        u = self.place[0] + x * width.max() / 2 * self.stretch / proto_hair.TEXTURE_ACROSS
        v = self.place[1] + wanted / proto_hair.TEXTURE_ALONG
        uv = numpy.stack(numpy.broadcast_arrays(u[None, :], v[:, None]), axis=-1)
        shade = numpy.interp(at, [0, 0.22, 1], [self.spec.get("shade", 0.8), 1.0, 1.0]) * self.tone
        # The strands begin over the root and end over the tip, the outer ones first.
        root, fray = self.spec.get("root", 1.5) * CM, self.spec.get("fray", 0.2)
        edge = numpy.interp(at, [0.5, 0.85], [0.0, 0.35])[:, None] * numpy.abs(x) ** 3
        cover = numpy.minimum((wanted / max(root, 1e-6))[:, None] + 0.12, ((1 - at) / max(fray, 1e-6))[:, None] + 0.02)
        cover = numpy.clip(cover - edge, 0.0, 1.0)
        return proto_hair.Piece(vertices.reshape(-1, 3), faces_of(len(points), len(x)), uv.reshape(-1, 2),
                                (shade[:, None] * painted[None, :]).reshape(-1), proto_hair.STRANDS,
                                normals.reshape(-1, 3), cover.reshape(-1))


def between(guides, spot):
    """The guide at [spot] (0 the first, 1 the last), between its neighbours."""
    if len(guides) == 1:
        return guides[0]
    where = min(max(spot, 0.0), 1.0) * (len(guides) - 1)
    first = min(int(where), len(guides) - 2)
    share = where - first
    return tuple(p * (1 - share) + q * share for p, q in zip(guides[first], guides[first + 1]))


def layer_clumps(layer, rng, body):
    """Every clump of [layer], between its guides."""
    guides = [resolve(curve, body) for curve in layer["guides"]]
    if len({len(guide[0]) for guide in guides}) != 1:
        fail("a layer's guides must have the same number of points")
    count = layer["clumps"]
    group, pull = layer.get("gather", [1, 0.0])
    shortest, longest = layer.get("length", [0.92, 1.0])
    earliest, latest = layer.get("start", [0.0, 0.0])
    made = []
    for mirrored in ([False, True] if layer.get("mirror") else [False]):
        flip = [-1.0, 1.0, 1.0] if mirrored else [1.0, 1.0, 1.0]
        left, shared = 0, None
        for i in range(count):
            if left == 0:
                # Locks of unlike sizes, each with a length and a lie of its own.
                left = max(int(round(group * rng.uniform(0.6, 1.4))), 1)
                shared = {"spot": (i + left / 2 + rng.uniform(-0.3, 0.3)) / count, "reach": rng.uniform(0, 1),
                          "phase": rng.uniform(0, 2 * math.pi), "hand": 1.0 if rng.random() < 0.5 else -1.0}
            left -= 1
            spot = (i + 0.5 + rng.uniform(-0.35, 0.35)) / count
            begin = rng.uniform(earliest, latest)
            reach = shortest + (longest - shortest) * (0.65 * shared["reach"] + 0.35 * rng.uniform(0, 1))
            lift = rng.uniform(0, 0.8) * layer["thickness"] * CM
            lines = []
            for where in (spot, shared["spot"]):
                places, lifts, on_head = between(guides, where)
                lines.append(curve_line(places * flip, lifts + lift, on_head, body, begin, reach))
            share = (pull * numpy.linspace(0, 1, FINE) ** 1.4)[:, None]
            made.append(Clump(lines[0] * (1 - share) + lines[1] * share, layer, rng, shared, body))
    return made


# --- Braids ----------------------------------------------------------------------------


class Braid:
    """A plait of three strands, its tie and its loose end's clumps."""

    def __init__(self, spec, rng, body):
        places, lifts, on_head = resolve(spec["path"], body)
        self.width, self.depth, self.strand = (
            numpy.array(spec[key], dtype=float) * CM for key in ("width", "depth", "strand"))
        self.turns, self.tie = spec["turns"], spec.get("tie", 0.85)
        at = numpy.linspace(0.0, 1.0, FINE)
        path = curve_line(places, lifts, on_head, body)
        path = keep_off(path, numpy.interp(at, [0, 1], self.depth / 2 + self.strand * 0.3) + CLEAR, body)
        self.path = smooth(even(path, FINE), SMOOTH)
        self.places = rng.uniform(0, 1, (4, 2))
        self.uneven = rng.uniform(-1, 1, (3, 3))
        end = self.frame(numpy.array([self.tie - 0.02, self.tie]))
        self.end = end[0][-1], end[1][-1], end[2][-1]
        tail = spec["tail"]
        rest = even(self.frame(numpy.linspace(self.tie - 0.01, 1.0, FINE))[0], FINE)
        self.tail = []
        for i in range(tail["clumps"]):
            around = 2 * math.pi * i / tail["clumps"]
            spread = numpy.sin(numpy.linspace(0, 1, FINE) * 2.2) * tail.get("spread", 1.0) * CM * rng.uniform(0.5, 1.1)
            aside = self.end[2] * math.cos(around) + self.end[1] * math.sin(around)
            line = rest + aside[None, :] * (self.strand[1] * 0.2 + spread)[:, None]
            shared = {"phase": rng.uniform(0, 2 * math.pi), "hand": 1.0}
            self.tail.append(Clump(even(line[:int(FINE * rng.uniform(0.8, 1.0))], FINE), tail, rng, shared, body))

    def frame(self, at):
        """The plait's middle, way out and way across at the shares [at] of
        its path."""
        _, out, across = frames(self.path, outward(self.path))
        own = numpy.linspace(0.0, 1.0, FINE)
        return (at_places(self.path, own, at), unit_rows(at_places(out, own, at)),
                unit_rows(at_places(across, own, at)))

    def meshes(self, lod):
        share = numpy.linspace(0.0, 1.0, int(lod["per_turn"] * self.turns) + 1)
        middle, out, across = self.frame(share * self.tie)
        swell = numpy.interp(share, [0, 0.1, 0.8, 1], [0.42, 1.0, 0.95, 0.5])
        angle = math.pi * self.turns * share * 2 / 3
        width, depth, strand = (numpy.interp(share, [0, 1], pair) for pair in (self.width, self.depth, self.strand))
        pieces = []
        for k in range(3):
            turn = angle + 2 * math.pi * k / 3
            # No two crossings of a real plait are as tight.
            loose = 1 + 0.10 * sum(amount * numpy.sin((3.1 + 2.3 * i) * angle / 2 + 2 * k + i)
                                   for i, amount in enumerate(self.uneven[k]))
            aside = numpy.sin(turn) * width / 2 * swell * 0.55
            over = numpy.sin(2 * turn)
            line = middle + across * (aside * loose)[:, None] + out * (over * depth / 2 * swell * 0.6)[:, None]
            _, strand_out, strand_across = frames(line, out)
            # In front, a strand swells; where it passes behind, it is squeezed and dark.
            thick = strand * swell * loose
            pieces.append(tube(line, strand_out, strand_across, thick * (1.12 + 0.2 * over),
                               thick * (0.95 + 0.15 * over), lod["sides"], 0.1 if lod["sides"] > 6 else 0.0,
                               0.74 + 0.26 * over, self.places[k]))
        if lod["sides"] > 4:
            axis = unit_rows(self.path[-1] - self.path[-4])
            band = self.end[0] + axis * numpy.linspace(-0.011, 0.011, 5)[:, None]
            size = self.strand[1] * 1.15 * numpy.array([0.8, 1.06, 1.1, 1.06, 0.8])
            pieces.append(tube(band, numpy.tile(self.end[1], (5, 1)), numpy.tile(self.end[2], (5, 1)), size * 1.1,
                               size, lod["sides"], 0.0, numpy.full(5, 0.45), self.places[3]))
        return pieces + [clump.mesh(lod) for clump in self.tail]


# --- Main --------------------------------------------------------------------------------


def check(style):
    """Exits naming a field no layer has: a typo would otherwise go unseen."""
    for layer in style.get("layers", []) + [spec["tail"] for spec in style.get("braids", [])]:
        unknown = set(layer) - LAYER_FIELDS
        if unknown:
            fail(f"{style['id']}: a layer has no {', '.join(sorted(unknown))}")


def build(style, out_dir, shade):
    check(style)
    bpy.ops.wm.read_homefile(use_empty=True)
    body = fit_hair.Body()
    rng = numpy.random.default_rng(style.get("seed", 0))
    layers = [layer_clumps(layer, rng, body) for layer in style.get("layers", [])]
    braids = [Braid(spec, rng, body) for spec in style.get("braids", [])]
    lods = []
    for i, lod in enumerate(LODS):
        parts = [proto_hair.scalp_cap(style, body, None, CAP_OCCLUSION, True, lod["cap"])]
        for clumps in layers:
            parts += [clump.mesh(lod) for clump in clumps[::lod["keep"]]]
        for braid in braids:
            parts += braid.meshes(lod)
        lods.append(proto_hair.build_object(style["id"] + (f"_lod{i}" if i else ""), parts))
    count = sum(len(clumps) for clumps in layers)
    triangles = proto_hair.write(out_dir, style, "B", lods, {proto_hair.STRANDS: ("strands.png", shade)},
                                 {"clumps": count, "strands": True})
    print(f"{PROG}: {style['id']}: {count} clumps, {len(braids)} braids, {'/'.join(map(str, triangles))} triangles")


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
