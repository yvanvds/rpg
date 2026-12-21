"""The clumps and braids of a procedural hairstyle (docs/DESIGN.md, "Hair and
beards"; #179, improved in #202, in the game since #203): clumps swept along
guide curves over the base body's head, above a scalp cap (hair_scalp.py).
No AI model and no GPU: each style is a data file. build_hair.py builds the
styles and writes them to assets/hair/.

A style (tools/blender/hair/<id>.json; its "id", "name", "kind", "replaces",
"hairline", "edge" and "whorl" are hair_scalp.py's) has "layers", "braids",
"buns" and "tails". A curve is a list of points, each
either on the head,

    [azimuth, elevation, lift]     degrees from the cranium's middle, and
                                   centimetres off the skin

or hanging free of it,

    ["p", x, y, z]                 centimetres from the cranium's middle: x to
                                   the character's left, y to the back, z up

A beard's ("kind": "beard", #205) are taken from the middle of the jaw
instead (hair_scalp.BEARD_CENTRE), and its curves lie over the face's outer
skin. A beard's clumps also thin out with its area's soft edge
(hair_scalp.edge_cover(), #218): a clump that roots near the cheek's edge
starts as thinly as the cap there, rather than in a row of dark tips, until
it is LIMIT_REACH (3 cm) along its line.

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
    roll         [cm, turns, from]: from that share of its length on, its
                 end rolls up in a flat spiral lying on the sheet, the circle
                 that radius at first, narrowing (#204): tight curls. A
                 fourth number, degrees, stands the spiral up off the sheet
                 (#222; 90: upright, a loop over its root), so that seen from
                 above it is not a flat whorl
    gather       [clumps, share]: so many neighbours at a time lean together
                 towards their tips, by that share, and sway and curl alike:
                 bigger locks, with gaps between them, instead of a curtain
    start        [earliest, latest], the share of the curve where a clump
                 begins: roots spread over the scalp instead of in one row
    scatter      true: the roots spread evenly over "start" and across the
                 guides (a golden-ratio lattice), not at random (#222): short
                 curls that cover the head without bare patches
    length       [shortest, longest], the share of the curve a clump follows
    span         [shortest, longest], in place of "length": the share of the
                 curve a clump follows from where it begins (#222), so that
                 clumps that begin far along it are as long as the others
    flick        cm the tips turn outwards
    root, fray   cm over which a clump's strands begin at its root (1.5), and
                 the share of it over which they end at its tip (0.2)
    tip          the share of its width a clump keeps at its very end (0.26):
                 more, with more fray, ends a lock in a brush of strands
                 rather than a point (a fringe: 0.6, fray 0.4)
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
Without a "tail" (#220) the plait runs the whole path, untied: a crown braid
round the head, its end over its start. With "mirror" (#221) the braid is made
again on the other side, its path's mirror image: twin braids. A beard's
braid hangs from the chin (#225; hanging()): build_hair.py keeps it on the
neck bone rather than the chest.

Hair gathered by a tie (#220) is a layer whose guides all end at the tie,
and what the tie holds:

    "buns"       hair wound into a mass (a knot, a bun): its "centre" (a
                 point), its "axis" ([azimuth, elevation]; out from the
                 cranium's middle unless given), its "size" [radius, height]
                 cm, and "clumps" that wind "turns" times round the axis
                 from its foot up over its top, where they tuck in, the
                 inner under the outer: the strands of one twisted "rope"
                 [radius cm, twists per turn] (#226), so that the hair
                 runs across the rope, not in coils stacked up the mass
    "tails"      hair that hangs from a tie (a ponytail): "clumps" along its
                 "path" (a curve, from the tie on), spread round it as far as
                 its "radius" [at the tie, at its widest, at its end] cm,
                 each its own "length" [shortest, longest] of it, the inner
                 under the outer

Either takes a clump's fields (a layer's "width", "thickness", "twist",
"jitter", "wave", "curl", "flick", "vary", "root", "fray", "tip", "shade" and
"tone"), and may have a "tie": a band round its foot, its "radius" and
"width" cm, painted "shade" dark (TIE_SHADE). Their clumps are lit and laid
out as the mass they are part of, not as the whole head of hair.

Every clump is kept off the body's skin, and over the chest and shoulders off
the outermost chest piece too (Rest). Once all are made they are settled
(settle(), #213), layer by layer: a vertex that lay under the skin, a chest
piece or a clump settled before it is moved over it, so wide locks don't dip
under a breastplate's collar and crossing locks don't cut through one
another. A clump's root lies on the scalp wherever along its guide it begins
(ROOT_RISE). The same file always gives the same mesh: everything random
comes from the style's "seed". Each style is made at
three levels of detail (LODS), of the same clumps.
"""

import math
import os
import sys

import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hair_body  # noqa: E402
import hair_scalp  # noqa: E402

PROG = "hair_clumps.py"
CM = 0.01
LAYER_FIELDS = {"_comment", "guides", "clumps", "width", "vary", "thickness", "twist", "jitter", "wave", "curl",
                "roll", "gather", "start", "scatter", "length", "span", "flick", "root", "fray", "tip", "mirror",
                "shade", "tone", "spread"}
# A clump's own fields, which a bun's and a tail's clumps take too (#220).
CLUMP_FIELDS = {"_comment", "clumps", "width", "vary", "thickness", "twist", "jitter", "wave", "curl", "flick",
                "root", "fray", "tip", "shade", "tone"}
BUN_FIELDS = CLUMP_FIELDS | {"centre", "axis", "size", "turns", "rope", "tie"}
TAIL_FIELDS = CLUMP_FIELDS | {"path", "radius", "length", "tie"}
TIE_FIELDS = {"_comment", "radius", "width", "shade"}
BRAID_FIELDS = {"_comment", "path", "width", "depth", "strand", "turns", "tie", "tail", "mirror"}
# The levels of detail: "across" a clump's strips of faces (one less where
# it is narrower than NARROW metres, down to two), "step" the length
# (metres) and "turn" the bend (radians) one ring of it spans at most, "keep"
# one clump in so many ("wide": times wider), a braid's "sides" and rings per
# crossing, how fine the scalp cap is ("cap": the icosphere's subdivisions;
# a beard's "skin": the share of the skin's faces it keeps), and how many
# times finer along the hairline ("refine"; a beard's "skin_refine": its
# cap's edge is long for its area), and how far (metres) off the skin the
# middles of the scalp cap's solid faces keep ("clear", #223: hair_scalp.
# CAP_CLEAR; it is made finer where they would not). LOD2 is seen from too
# far for a sagging face to show, and a stubble cap, 1 mm off the skin,
# would sag there all over.
LODS = (
    {"across": 4, "step": 0.030, "turn": 0.26, "keep": 1, "wide": 1.0, "sides": 7, "per_turn": 11, "cap": 3, "skin": 1.0,
     "refine": 2, "skin_refine": 1, "clear": hair_scalp.CAP_CLEAR},
    {"across": 3, "step": 0.070, "turn": 0.80, "keep": 1, "wide": 1.05, "sides": 5, "per_turn": 5, "cap": 3, "skin": 1.0,
     "clear": hair_scalp.CAP_CLEAR},
    {"across": 2, "step": 0.100, "turn": 1.20, "keep": 2, "wide": 1.7, "sides": 4, "per_turn": 3, "cap": 3, "skin": 0.25},
)
MOST_RINGS = 44
NARROW = 0.024
# How much of its width a clump keeps at its very end, unless its layer says
# ("tip").
TIP = math.sqrt(0.07)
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
# A clump's lift off the head grows from nothing over its first ROOT_RISE
# metres: its root lies on the scalp, wherever along its guide it begins.
ROOT_RISE = 0.03
# Settling (settle()): every vertex of a clump stays REST_CLEAR (metres) off
# what it rests on (the skin, a breastplate), its edges too; where it lay
# less than CROSS_REACH times its own thickness under a clump settled before
# it, it passes GAP over it. The moves are eased over SETTLE_EASE metres
# along the clump, and a clump lifts over another only from SETTLE_FROM (its
# share of the length from the root on, over as much again), so roots stay
# on the scalp. SETTLE_ROUNDS at most, as a move can bring it under another.
REST_CLEAR = 0.0025
GAP = 0.0015
CROSS_REACH = 1.2
SETTLE_EASE = 0.025
SETTLE_FROM = 0.06
SETTLE_ROUNDS = 3
# A beard's edge thins a clump out over its first LIMIT_REACH metres (Clump.
# mesh()).
LIMIT_REACH = 0.03
# A beard's braid (#225) hangs (Braid.meshes(), hanging()): wholly down to
# BRAID_HANG[0] of its path, its end by BRAID_HANG[1].
BRAID_HANG = (0.5, 0.6)
# A bun's clumps (#220) begin this share of its height up from its base (-1:
# its very foot), where its tie is, and (#226) its rope ends this share of
# its height up from its middle, where it tucks in; a tail is widest this
# share of its path from its tie; a tie is painted this dark.
BUN_FOOT = 0.8
BUN_TOP = 0.85
TAIL_WIDEST = 0.3
TIE_SHADE = 0.45
# A layer's "scatter" (#222) steps each clump's start on by this share of its
# range: the golden ratio's, so that no two land near one another.
SCATTER_STEP = (math.sqrt(5.0) - 1.0) / 2.0


def fail(message):
    sys.exit(f"{PROG}: {message}")


# --- Curves --------------------------------------------------------------------


def resolve(curve, frame):
    """[curve]'s points as (n, 3) places (metres), (n,) lifts off the skin
    and (n,) 1 where a point lies on the head, 0 where it hangs free, seen
    from [frame] (hair_scalp.Frame)."""
    places, lifts, on_head = [], [], []
    for point in curve:
        if point[0] == "p":
            places.append(frame.centre + numpy.array(point[1:4], dtype=float) * CM)
            lifts.append(0.0)
            on_head.append(0.0)
        else:
            towards = hair_scalp.direction(point[0], point[1])
            lift = (point[2] if len(point) > 2 else 0.5) * CM
            radius = hair_scalp.skin_radius(frame, [towards])[0]
            if numpy.isnan(radius):
                fail(f"the point {point} lies on no skin")
            places.append(frame.centre + towards * (radius + lift))
            lifts.append(lift)
            on_head.append(1.0)
    return numpy.array(places), numpy.array(lifts), numpy.array(on_head)


spline = hair_scalp.spline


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


def curve_line(places, lifts, on_head, frame, start=0.0, reach=1.0, rise=0.0):
    """The curve as a fine line: where it runs on the head, its height above
    the skin is the points' lifts', not the straight line's between them.
    Over its first [rise] metres the lift grows from nothing, so a line that
    begins partway along a curve that stands off the head (a clump's
    "start") still begins on the scalp (#213)."""
    at = numpy.linspace(start, reach, FINE)
    line = spline(places, at)
    knots = numpy.linspace(0, 1, len(lifts))
    lift = numpy.maximum(spline(lifts, at)[:, 0], 0.0)
    if rise > 0:
        grown = numpy.clip(arc(line) / rise, 0.0, 1.0)
        lift = lift * grown * grown * (3 - 2 * grown)
    head = numpy.interp(at, knots, on_head)
    out = line - frame.centre
    unit = out / numpy.maximum(numpy.linalg.norm(out, axis=1, keepdims=True), 1e-9)
    radius = hair_scalp.skin_radius(frame, unit)
    known = ~numpy.isnan(radius)
    placed = frame.centre + unit * (numpy.nan_to_num(radius) + lift)[:, None]
    share = numpy.clip(head, 0.0, 1.0)
    share = numpy.where(known, share * share * (3 - 2 * share), 0.0)[:, None]
    return smooth(even(line * (1 - share) + placed * share, FINE), SMOOTH)


class Rest:
    """What hair lies on: the [body]'s skin and, where the skin is in
    GEAR_ZONES, the outermost of the chest pieces [gear] (hair_body.
    chest_trees()) over it. So hair lies on a breastplate rather than through
    it, and stands that far off a bare chest or back, as a beard does. Its
    [frame] (hair_scalp.Frame; the cranium's unless given) is where the
    style's angles are seen from."""

    GEAR_ZONES = ("torso", "shoulders")

    def __init__(self, body, gear=(), frame=None):
        self.body = body
        self.frame = frame or hair_scalp.Frame(hair_scalp.CENTRE, body.tree)
        self.gear = list(gear)
        self.over_gear = numpy.isin(numpy.array(body.zone_names), self.GEAR_ZONES)

    def depth(self, points):
        """How far (metres) each of [points] lies above what it rests on, and
        the skin's normal under it."""
        depth, location, normal, face = hair_body.signed_distance(self.body.tree, points)
        if self.gear:
            over = self.over_gear[self.body.face_zones[face]]
            depth[over] -= hair_body.gear_thickness(location[over], normal[over], self.gear)
        return depth, normal


def keep_off(points, clear, rest, rounds=5):
    """Moves [points] out until each lies [clear] (metres) off what they rest
    on ([rest], a Rest), the moves eased along the line."""
    index = numpy.arange(len(points))
    near = numpy.exp(-0.5 * ((index[None, :] - index[:, None]) / 4.0) ** 2)
    for _ in range(rounds):
        depth, normal = rest.depth(points)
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
    out = points - [0.0, AXIS_Y, hair_scalp.CENTRE[2]]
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


def tube(points, out, across, width, thickness, sides, grooves, shade, place, anchors=None):
    """A closed tube along [points], for braids and their ties: round, with
    [grooves] along it, painted [shade] (per point), each ring anchored at
    its point of [anchors] (Piece; its middle unless given)."""
    turn = numpy.linspace(0, -2 * math.pi, sides + 1)  # The first side again at the end, so its UVs need not wrap.
    size = 1.0 + grooves * numpy.cos(3 * turn)
    x, y = numpy.cos(turn) * size, numpy.sin(turn) * size
    vertices = (points[:, None, :] + across[:, None, :] * (x[None, :] * width[:, None] / 2)[..., None]
                + out[:, None, :] * (y[None, :] * thickness[:, None] / 2)[..., None])
    normals = across[:, None, :] * numpy.cos(turn)[None, :, None] + out[:, None, :] * numpy.sin(turn)[None, :, None]
    u = place[0] - turn / (2 * math.pi) * 3.4 * width.max() / 2 / hair_scalp.TEXTURE_ACROSS * 1.8
    v = place[1] + arc(points) / hair_scalp.TEXTURE_ALONG
    uv = numpy.stack(numpy.broadcast_arrays(u[None, :], v[:, None]), axis=-1)
    anchors = numpy.repeat(points if anchors is None else anchors, sides + 1, axis=0)
    return hair_scalp.Piece(vertices.reshape(-1, 3), faces_of(len(points), sides + 1), uv.reshape(-1, 2),
                            numpy.repeat(shade, sides + 1), hair_scalp.STRANDS, normals.reshape(-1, 3), anchors=anchors)


def profile(width, at, tip=TIP):
    """A clump's width along it: [root, middle, tip], the middle at 45%,
    then narrowing over the last quarter, whose strands end one by one, to
    [tip] of it at the very end."""
    flat = numpy.interp(at, [0.0, 0.15, 0.45, 0.78, 1.0],
                        [width[0], (width[0] + width[1]) / 2, width[1], width[2], width[2] * 0.8])
    narrowing = 1.0 - tip * tip
    return flat * numpy.sqrt(numpy.clip(1.0 - narrowing * (numpy.clip(at - 0.6, 0.0, None) / 0.4) ** 2.2, 0.0, 1.0))


class Clump:
    """One clump, worked out but not yet meshed: its fine line, its own
    random shape, and what its layer (or a braid's tail) says of it."""

    def __init__(self, line, spec, rng, shared, rest, away=None):
        """[shared] is what its gathered neighbours have in common: the phase
        of their waves and curls; [rest] (a Rest) what it lies on. [away]
        (a function of points) is the way out of the mass it is part of
        (#220: a bun's, a tail's); the whole head of hair's (outward())
        unless given."""
        self.spec = spec
        self.away = away or outward
        # Its line before it waves, curls and rolls: what its rings are
        # anchored on (anchors()).
        self.base = line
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
        _, out, across = frames(line, self.away(line))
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
        if "roll" in spec:
            line = rolled(line, spec, rng, shared["hand"])
        self.line = keep_off(line, CLEAR + 0.3 * self.thickness(at), rest)
        self.settled = None
        self.rank = 0.0

    def thickness(self, at):
        """How far (metres) it arches out of the sheet: flat at the root, so no
        opening shows along a parting or the hairline."""
        return self.spec["thickness"] * CM * numpy.interp(at, [0, 0.05, 0.2, 0.5, 0.85, 1],
                                                          [0.08, 0.35, 0.85, 1.0, 0.65, 0.2])

    def geometry(self, lod):
        """The clump's arched strip at [lod] (one of LODS), before it is
        painted: a dict of its rings' distances along it ("wanted") and
        shares of its length ("at"), their middles, ways out and across, the
        strip's places across (x, -1 to 1) and up (y), and its vertices
        (rings, columns, 3)."""
        along = arc(self.line)
        wanted = rings_of(self.line, lod)
        points = at_places(self.line, along, wanted)
        length = along[-1]
        at = wanted / length
        _, out, across = frames(points, self.away(points))
        angle = self.turn * at
        cos, sin = numpy.cos(angle)[:, None], numpy.sin(angle)[:, None]
        out, across = out * cos + across * sin, across * cos - out * sin
        width = profile(numpy.array(self.spec["width"], dtype=float) * CM * self.width_scale * lod["wide"], at,
                        self.spec.get("tip", TIP))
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
        vertices = (points[:, None, :] + across[:, None, :] * (x[None, :] * width[:, None] / 2)[..., None]
                    + out[:, None, :] * (y[None, :] * thick[:, None] / 2)[..., None])
        if self.settled is not None:
            vertices = vertices + self.settled_moves(wanted, x)
        return {"wanted": wanted, "at": at, "points": points, "out": out, "across": across, "width": width,
                "x": x, "y": y, "cut": cut, "vertices": vertices}

    def settled_moves(self, wanted, x):
        """The moves settle() gave the clump's vertices, at the rings
        [wanted] metres along it and the places [x] across it: (rings,
        columns, 3)."""
        known, across, moves = self.settled
        rows = numpy.stack([numpy.stack([numpy.interp(wanted, known, moves[:, c, i]) for i in range(3)], axis=1)
                            for c in range(len(across))], axis=1)
        return numpy.stack([numpy.stack([numpy.interp(x, across, rows[r, :, i]) for i in range(3)], axis=1)
                            for r in range(len(wanted))])

    def settle_by(self, shape, moves):
        """Adds [moves] (rings, columns, 3) of the vertices of [shape]
        (geometry() at LOD0) to the clump's settled moves: each eased over
        SETTLE_EASE metres along the clump, and over half its neighbours'
        across it, the largest move near a vertex counting most."""
        wanted = shape["wanted"]
        size = numpy.linalg.norm(moves, axis=2)
        near = numpy.exp(-0.5 * ((wanted[:, None] - wanted[None, :]) / SETTLE_EASE) ** 2)
        eased = (near[:, :, None] * size[None, :, :]).max(axis=1)
        towards = unit_rows(numpy.einsum("rs,scd->rcd", near, moves))
        side = eased.copy()
        side[:, 1:] = numpy.maximum(side[:, 1:], 0.5 * eased[:, :-1])
        side[:, :-1] = numpy.maximum(side[:, :-1], 0.5 * eased[:, 1:])
        field = towards * side[..., None]
        if self.settled is not None:
            field = field + self.settled_moves(wanted, shape["x"])
        self.settled = (wanted, shape["x"], field)

    def mesh(self, lod, limit=None):
        """The clump at [lod] (one of LODS): an arched strip, open below.
        [limit] (a function of points) is how much of its strands there may
        be near its root, over its first LIMIT_REACH metres (a beard's edge,
        hair_scalp.edge_cover(), #218)."""
        shape = self.geometry(lod)
        wanted, at, points, out, across = (shape[key] for key in ("wanted", "at", "points", "out", "across"))
        x, y, cut, vertices = shape["x"], shape["y"], shape["cut"], shape["vertices"]
        width = shape["width"]
        painted = numpy.clip(1.0 - 0.9 * cut, 0.5, 1.0) * numpy.interp(numpy.abs(x), [0, 0.6, 1], [1.0, 0.98, 0.72])
        slope = numpy.gradient(y, x)
        facing = unit_rows(numpy.stack([-slope * 0.8, numpy.ones(len(x))], axis=1))
        normals = across[:, None, :] * facing[None, :, :1] + out[:, None, :] * facing[None, :, 1:]
        head = unit_rows(self.away(points) + 0.35 * out)
        normals = unit_rows(normals * (1 - LEAN) + head[:, None, :] * LEAN)
        u = self.place[0] + x * width.max() / 2 * self.stretch / hair_scalp.TEXTURE_ACROSS
        v = self.place[1] + wanted / hair_scalp.TEXTURE_ALONG
        uv = numpy.stack(numpy.broadcast_arrays(u[None, :], v[:, None]), axis=-1)
        shade = numpy.interp(at, [0, 0.22, 1], [self.spec.get("shade", 0.8), 1.0, 1.0]) * self.tone
        # The strands begin over the root and end over the tip, the outer ones first.
        root, fray = self.spec.get("root", 1.5) * CM, self.spec.get("fray", 0.2)
        edge = numpy.interp(at, [0.5, 0.85], [0.0, 0.35])[:, None] * numpy.abs(x) ** 3
        # From none at the root (#213: a row of strands where a clump began
        # showed as a dashed line along a parting).
        cover = numpy.minimum((wanted / max(root, 1e-6))[:, None], ((1 - at) / max(fray, 1e-6))[:, None] + 0.02)
        cover = numpy.clip(cover - edge, 0.0, 1.0)
        anchors = self.anchors(at)
        if limit is not None:
            free = numpy.clip(wanted / LIMIT_REACH, 0.0, 1.0)
            cover = numpy.minimum(cover, numpy.maximum(limit(anchors), free * free * (3 - 2 * free))[:, None])
        return hair_scalp.Piece(vertices.reshape(-1, 3), faces_of(len(points), len(x)), uv.reshape(-1, 2),
                                (shade[:, None] * painted[None, :]).reshape(-1), hair_scalp.STRANDS,
                                normals.reshape(-1, 3), cover.reshape(-1),
                                numpy.repeat(anchors, len(x), axis=0)).hung(roots=self.base[0])

    def anchors(self, at):
        """Where the rings at the shares [at] of its length are anchored
        (hair_scalp.Piece, #218): on its line before it waved, curled and
        rolled, at the same share of its length, so a curl's turns move as
        one."""
        along = arc(self.base)
        return at_places(self.base, along, numpy.clip(at, 0.0, 1.0) * along[-1])


def rolled(line, spec, rng, hand):
    """[line] (FINE points) with its end rolled up (a layer's "roll",
    #204: [cm, turns, from]): from that share of its length on, it winds
    round in a flat spiral that lies on the sheet, the circle that radius
    at first and narrowing to a quarter of it, each round a clump's
    thickness further out, so the rounds lie on one another rather than in
    one another: a curl's end seen face-on, as in tight curls. [hand] is
    which way it turns. A fourth number in the roll (#222) stands the
    spiral up by so many degrees, about the line's own direction: at 90 it
    is upright, a loop that rises over where it begins, its rounds side by
    side."""
    radius, turns, begin = spec["roll"][:3]
    stand = math.radians(spec["roll"][3]) if len(spec["roll"]) > 3 else 0.0
    radius *= CM * rng.uniform(0.8, 1.2)
    turns *= rng.uniform(0.85, 1.15)
    along = arc(line)
    first = int(numpy.searchsorted(along, along[-1] * begin))
    first = min(max(first, 2), len(line) - 2)
    # In the sheet: square to the way out of the head, even where the
    # clump still rises off the scalp, so the spiral lies on the hair
    # rather than standing up off it.
    out = outward(line[first:first + 1])[0]
    tangent = line[first + 1] - line[first - 1]
    tangent = unit_rows(tangent - out * (tangent @ out))
    across = numpy.cross(tangent, out)
    if stand:
        across, out = (across * math.cos(stand) + out * math.sin(stand) * hand,
                       out * math.cos(stand) - across * math.sin(stand) * hand)
    start = line[first]
    centre = start + across * radius * hand
    count = max(int(turns * 40), 8)
    angle = numpy.linspace(0.0, 2 * math.pi * turns, count)[1:]
    size = radius * (1 - 0.75 * angle / angle[-1])
    rise = spec["thickness"] * CM * angle / (2 * math.pi)
    spiral = (centre + size[:, None] * (-hand * across[None, :] * numpy.cos(angle)[:, None]
                                        + tangent[None, :] * numpy.sin(angle)[:, None]) + out[None, :] * rise[:, None])
    return even(numpy.concatenate([line[:first + 1], spiral]), FINE)


def between(guides, spot):
    """The guide at [spot] (0 the first, 1 the last), between its neighbours."""
    if len(guides) == 1:
        return guides[0]
    where = min(max(spot, 0.0), 1.0) * (len(guides) - 1)
    first = min(int(where), len(guides) - 2)
    share = where - first
    return tuple(p * (1 - share) + q * share for p, q in zip(guides[first], guides[first + 1]))


def layer_clumps(layer, rng, rest):
    """Every clump of [layer], between its guides, on [rest] (a Rest)."""
    guides = [resolve(curve, rest.frame) for curve in layer["guides"]]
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
            if layer.get("scatter"):
                begin = earliest + (latest - earliest) * ((i + 0.5) * SCATTER_STEP % 1.0)
            reach = shortest + (longest - shortest) * (0.65 * shared["reach"] + 0.35 * rng.uniform(0, 1))
            if "span" in layer:
                low, high = layer["span"]
                reach = min(begin + low + (high - low) * (reach - shortest) / max(longest - shortest, 1e-9), 1.0)
            lift = rng.uniform(0, 0.8) * layer["thickness"] * CM
            lines = []
            for where in (spot, shared["spot"]):
                places, lifts, on_head = between(guides, where)
                lines.append(curve_line(places * flip, lifts + lift, on_head, rest.frame, begin, reach, ROOT_RISE))
            share = (pull * numpy.linspace(0, 1, FINE) ** 1.4)[:, None]
            made.append(Clump(lines[0] * (1 - share) + lines[1] * share, layer, rng, shared, rest))
            made[-1].rank = lift
    return made


# --- Settling --------------------------------------------------------------------------


class Settled:
    """The clumps settled so far (settle()), at LOD0: their triangles and
    each one's bounds."""

    def __init__(self):
        self.clumps = []

    def add(self, shape):
        vertices = shape["vertices"]
        rings, columns = vertices.shape[:2]
        quads = numpy.array(faces_of(rings, columns), dtype=numpy.int64).reshape(-1, 4)
        flat = vertices.reshape(-1, 3)
        self.clumps.append({"points": flat, "triangles": numpy.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]]),
                            "low": flat.min(axis=0), "high": flat.max(axis=0)})

    def near(self, low, high):
        """One BVH of the settled clumps whose bounds meet [low]..[high], or
        None."""
        from mathutils.bvhtree import BVHTree
        found = [c for c in self.clumps if (c["low"] <= high).all() and (c["high"] >= low).all()]
        if not found:
            return None
        points, triangles, start = [], [], 0
        for c in found:
            points.append(c["points"])
            triangles.append(c["triangles"] + start)
            start += len(c["points"])
        return BVHTree.FromPolygons([tuple(p) for p in numpy.concatenate(points)],
                                    [tuple(t) for t in numpy.concatenate(triangles)])


def settle(clumps, rest):
    """Settles [clumps] (in order: each lies over those before it) on
    [rest] (a Rest), moving the vertices of each that lie under something
    (#213):

    - Under what it rests on: a clump's middle is kept off it as it is made
      (keep_off()), but a wide clump's edges could still dip under the
      collar of a breastplate or into the hollow of the neck. Every vertex
      is moved REST_CLEAR off it.
    - Under a clump settled before it, by less than CROSS_REACH of its own
      thickness: moved GAP over it. Wavy locks that cross, and neighbours
      that overlap, lie over one another instead of passing through one
      another, which showed as a stepped seam where they met.

    The moves are worked out at LOD0 and eased along and across the clump
    (Clump.settle_by()); every level of detail takes them (Clump.
    settled_moves()). A clump's line stays where it is, so the hair as a
    whole keeps its shape: only what lay under something moves."""
    from mathutils import Vector
    settled = Settled()
    for clump in clumps:
        reach = CROSS_REACH * clump.spec["thickness"] * CM
        for _ in range(SETTLE_ROUNDS):
            shape = clump.geometry(LODS[0])
            vertices = shape["vertices"]
            rings, columns = vertices.shape[:2]
            flat = vertices.reshape(-1, 3)
            depth, normal = rest.depth(flat)
            lack = numpy.maximum(REST_CLEAR - depth, 0.0).reshape(rings, columns)
            moves = normal.reshape(rings, columns, 3) * lack[..., None]
            tree = settled.near(flat.min(axis=0) - reach, flat.max(axis=0) + reach)
            if tree is not None:
                grown = numpy.clip((shape["at"] - SETTLE_FROM) / SETTLE_FROM, 0.0, 1.0)
                for r in numpy.flatnonzero(grown > 0):
                    out = Vector(shape["out"][r])
                    for c in range(columns):
                        hit, _, _, distance = tree.ray_cast(Vector(vertices[r, c]) - out * GAP, out, reach + GAP)
                        if hit is not None:
                            moves[r, c] += shape["out"][r] * distance * grown[r]
            if numpy.linalg.norm(moves, axis=2).max() < 2e-4:
                break
            clump.settle_by(shape, moves)
        settled.add(clump.geometry(LODS[0]))


# --- Braids ----------------------------------------------------------------------------


class Braid:
    """A plait of three strands, its tie and its loose end's clumps."""

    def __init__(self, spec, rng, rest):
        places, lifts, on_head = resolve(spec["path"], rest.frame)
        self.width, self.depth, self.strand = (
            numpy.array(spec[key], dtype=float) * CM for key in ("width", "depth", "strand"))
        # Without a "tail" (#220: a crown braid, its end lying over its
        # start), the plait runs the whole path and is not tied.
        tail = spec.get("tail")
        self.turns, self.tie = spec["turns"], spec.get("tie", 0.85 if tail else 1.0)
        at = numpy.linspace(0.0, 1.0, FINE)
        path = curve_line(places, lifts, on_head, rest.frame)
        path = keep_off(path, numpy.interp(at, [0, 1], self.depth / 2 + self.strand * 0.3) + CLEAR, rest)
        self.path = smooth(even(path, FINE), SMOOTH)
        self.places = rng.uniform(0, 1, (4, 2))
        self.uneven = rng.uniform(-1, 1, (3, 3))
        end = self.frame(numpy.array([self.tie - 0.02, self.tie]))
        self.end = end[0][-1], end[1][-1], end[2][-1]
        self.tail = []
        if not tail:
            return
        loose = even(self.frame(numpy.linspace(self.tie - 0.01, 1.0, FINE))[0], FINE)
        for i in range(tail["clumps"]):
            around = 2 * math.pi * i / tail["clumps"]
            spread = numpy.sin(numpy.linspace(0, 1, FINE) * 2.2) * tail.get("spread", 1.0) * CM * rng.uniform(0.5, 1.1)
            aside = self.end[2] * math.cos(around) + self.end[1] * math.sin(around)
            line = loose + aside[None, :] * (self.strand[1] * 0.2 + spread)[:, None]
            shared = {"phase": rng.uniform(0, 2 * math.pi), "hand": 1.0}
            self.tail.append(Clump(even(line[:int(FINE * rng.uniform(0.8, 1.0))], FINE), tail, rng, shared, rest))

    def frame(self, at):
        """The plait's middle, way out and way across at the shares [at] of
        its path."""
        _, out, across = frames(self.path, outward(self.path))
        own = numpy.linspace(0.0, 1.0, FINE)
        return (at_places(self.path, own, at), unit_rows(at_places(out, own, at)),
                unit_rows(at_places(across, own, at)))

    def meshes(self, lod):
        """The plait's three strands, its tie and its loose end at [lod],
        each hanging as hanging() says (a beard's: build_hair.py weights it
        so)."""
        share = numpy.linspace(0.0, 1.0, int(lod["per_turn"] * self.turns) + 1)
        middle, out, across = self.frame(share * self.tie)
        # It grows out of the hair gathered into it, instead of starting at
        # its full width in a knob (#213), and narrows to the tie.
        swell = numpy.interp(share, [0, 0.08, 0.22, 0.8, 1], [0.2, 0.6, 1.0, 0.95, 0.5])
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
                               0.74 + 0.26 * over, self.places[k], middle).hung(
                numpy.repeat(hanging(share * self.tie), lod["sides"] + 1)))
        if lod["sides"] > 4 and self.tail:
            axis = unit_rows(self.path[-1] - self.path[-4])
            band = self.end[0] + axis * numpy.linspace(-0.011, 0.011, 5)[:, None]
            size = self.strand[1] * 1.15 * numpy.array([0.8, 1.06, 1.1, 1.06, 0.8])
            pieces.append(tube(band, numpy.tile(self.end[1], (5, 1)), numpy.tile(self.end[2], (5, 1)), size * 1.1,
                               size, lod["sides"], 0.0, numpy.full(5, 0.45), self.places[3],
                               numpy.tile(self.end[0], (5, 1))).hung(hanging(self.tie)))
        return pieces + [clump.mesh(lod).hung(hanging(1.0)) for clump in self.tail]


def hanging(share):
    """How much of a braid hangs at [share] of its path (#225): stays on the
    neck bone, as a beard's chin does, rather than going onto the body under
    it (build_hair.hair_weights()): all of it down to BRAID_HANG[0], easing
    to BRAID_HANG[1] at its end. Weighted by height alone, its top on the
    chin and its end on the chest, a beard's braid swung out diagonally as
    the head turned."""
    t = numpy.clip((numpy.asarray(share, dtype=float) - BRAID_HANG[0]) / (1.0 - BRAID_HANG[0]), 0.0, 1.0)
    return 1.0 - (1.0 - BRAID_HANG[1]) * t * t * (3 - 2 * t)


# --- Buns and tails (#220) ------------------------------------------------------------


def tie_band(centre, axis, radius, width, lod, place, shade=TIE_SHADE):
    """A tie round gathered hair: a short round band about [axis] at
    [centre], [radius] (metres) round and [width] long, painted [shade]; at
    the levels of detail whose braids have more than four sides (none
    at LOD2, where the gathered hair alone shows it)."""
    if lod["sides"] <= 4:
        return []
    axis = unit_rows(numpy.asarray(axis, dtype=float))
    side = numpy.cross(axis, [0.0, 0.0, 1.0] if abs(axis[2]) < 0.9 else [0.0, 1.0, 0.0])
    side = unit_rows(side)
    band = centre + axis * numpy.linspace(-width / 2, width / 2, 5)[:, None]
    size = 2 * radius * numpy.array([0.9, 1.0, 1.03, 1.0, 0.9])
    return [tube(band, numpy.tile(side, (5, 1)), numpy.tile(numpy.cross(axis, side), (5, 1)), size, size,
                 lod["sides"] * 2, 0.0, numpy.full(5, shade), place, numpy.tile(centre, (5, 1)))]


class Bun:
    """Hair gathered and wound into a mass (a "buns" entry, #220): its
    clumps wind round its "axis" from its base up over its top, on a round
    mass "size" [radius, height] cm about its "centre", where their ends
    tuck in; with a "tie" round its base. Since #226 they are the strands
    of one rope, "rope" [radius cm, twists per turn], wound up the mass:
    wound side by side, each its own coil, they read as coils stacked up
    the bun."""

    def __init__(self, spec, rng, rest):
        self.spec = spec
        self.centre = resolve([spec["centre"]], rest.frame)[0][0]
        if "axis" in spec:
            axis = hair_scalp.direction(*spec["axis"])
        else:
            axis = self.centre - rest.frame.centre
        self.axis = unit_rows(axis)
        self.radius, self.height = (value * CM for value in spec["size"])
        side = unit_rows(numpy.cross(self.axis, [0.0, 0.0, 1.0] if abs(self.axis[2]) < 0.9 else [0.0, 1.0, 0.0]))
        other = numpy.cross(self.axis, side)
        self.base = self.centre - self.axis * self.height / 2
        self.place = rng.uniform(0, 1, 2)
        hand = 1.0 if rng.random() < 0.5 else -1.0
        count = spec["clumps"]
        turns = spec.get("turns", 1.0)
        at = numpy.linspace(0.0, 1.0, FINE)
        rope, twists = spec["rope"]
        rope *= CM
        # The rope's line (#226): from the foot, round and up the mass, each
        # turn higher, into its top, where it tucks in; a little inside the
        # mass, so its strands' outer sides make its surface.
        begin = rng.uniform(0, 2 * math.pi)
        angle = begin + hand * 2 * math.pi * turns * at
        height = -BUN_FOOT + (BUN_FOOT + BUN_TOP) * at ** 0.85
        tuck = 1.0 - 0.3 * numpy.clip((at - 0.85) / 0.15, 0.0, 1.0) ** 2
        round_ = numpy.sqrt(numpy.clip(1 - height * height, 0.0, 1.0)) * tuck
        towards = side * numpy.cos(angle)[:, None] + other * numpy.sin(angle)[:, None]
        surface = self.centre + self.axis * (height * self.height / 2)[:, None] + towards * (round_ * self.radius)[:, None]
        normal = unit_rows(towards * (round_ / self.radius)[:, None]
                           + self.axis * (height / (self.height / 2))[:, None])
        middle = surface - normal * rope
        tangent = unit_rows(numpy.gradient(middle, axis=0))
        up = unit_rows(numpy.cross(tangent, normal))
        made = []
        for i in range(count):
            # One strand of the rope: round its line as it is twisted, its
            # outer side seen across the rope, not along it.
            depth = rng.uniform(0.82, 1.0)
            twist = 2 * math.pi * (i + rng.uniform(-0.25, 0.25)) / count + hand * 2 * math.pi * twists * turns * at
            line = middle + (normal * numpy.cos(twist)[:, None] + up * numpy.sin(twist)[:, None]) * rope * depth
            shared = {"phase": rng.uniform(0, 2 * math.pi), "hand": hand}
            made.append((depth, Clump(even(line, FINE), spec, rng, shared, rest, self.away)))
        # The inner ones first: the outer lie over them.
        self.clumps = [clump for _, clump in sorted(made, key=lambda pair: pair[0])]

    def away(self, points):
        """Out of the mass, from its axis."""
        along = numpy.clip((points - self.centre) @ self.axis, -self.height / 4, self.height / 4)
        return unit_rows(points - (self.centre + along[:, None] * self.axis))

    def meshes(self, lod):
        tie = self.spec.get("tie")
        pieces = []
        if tie:
            pieces += tie_band(self.base + self.axis * tie.get("width", 1.0) * CM * 0.3, self.axis,
                               tie["radius"] * CM, tie.get("width", 1.0) * CM, lod, self.place,
                               tie.get("shade", TIE_SHADE))
        return pieces + [clump.mesh(lod) for clump in self.clumps[::lod["keep"]]]


class Tail:
    """Hair that hangs from a tie (a "tails" entry, #220: a ponytail): its
    clumps run along its "path", from the tie on, spread round it as far as
    its "radius" [at the tie, at its widest, at its end] cm, the inner ones
    under the outer; with a "tie" round its start."""

    def __init__(self, spec, rng, rest):
        self.spec = spec
        places, lifts, on_head = resolve(spec["path"], rest.frame)
        at = numpy.linspace(0.0, 1.0, FINE)
        radius = numpy.interp(at, [0.0, TAIL_WIDEST, 1.0], spec["radius"]) * CM
        path = curve_line(places, lifts, on_head, rest.frame)
        path = keep_off(path, radius * 0.8 + CLEAR, rest)
        self.path = smooth(even(path, FINE), SMOOTH)
        self.place = rng.uniform(0, 1, 2)
        _, out, across = frames(self.path, outward(self.path))
        count = spec["clumps"]
        shortest, longest = spec.get("length", [0.85, 1.0])
        made = []
        for i in range(count):
            angle = 2 * math.pi * (i + rng.uniform(-0.3, 0.3)) / count
            depth = math.sqrt(rng.uniform(0.1, 1.0))
            way = out * math.cos(angle) + across * math.sin(angle)
            line = self.path + way * (radius * depth)[:, None]
            reach = rng.uniform(shortest, longest)
            shared = {"phase": rng.uniform(0, 2 * math.pi), "hand": 1.0 if rng.random() < 0.5 else -1.0}
            line = even(line[:max(int(FINE * reach), 4)], FINE)
            made.append((depth, Clump(line, spec, rng, shared, rest, self.away)))
        self.clumps = [clump for _, clump in sorted(made, key=lambda pair: pair[0])]

    def away(self, points):
        """Out of the tail, from its path; where a clump runs along the path
        itself, the whole head of hair's way out."""
        apart = points[:, None, :] - self.path[None, :, :]
        nearest = numpy.argmin((apart * apart).sum(axis=2), axis=1)
        return unit_rows(points - self.path[nearest] + 0.003 * outward(points))

    def meshes(self, lod):
        tie = self.spec.get("tie")
        pieces = []
        if tie:
            axis = unit_rows(self.path[2] - self.path[0])
            pieces += tie_band(self.path[0] + axis * tie.get("width", 1.0) * CM * 0.2, axis, tie["radius"] * CM,
                               tie.get("width", 1.0) * CM, lod, self.place, tie.get("shade", TIE_SHADE))
        return pieces + [clump.mesh(lod) for clump in self.clumps[::lod["keep"]]]


# --- A style ----------------------------------------------------------------------------


def check(style):
    """Exits naming a field no layer, braid, bun, tail or tie has: a typo
    would otherwise go unseen."""
    for layer in style.get("layers", []) + [spec["tail"] for spec in style.get("braids", []) if "tail" in spec]:
        unknown = set(layer) - LAYER_FIELDS
        if unknown:
            fail(f"{style['id']}: a layer has no {', '.join(sorted(unknown))}")
    for kind, fields, required in (("braids", BRAID_FIELDS, ("path", "width", "depth", "strand", "turns")),
                                   ("buns", BUN_FIELDS, ("centre", "size", "rope", "clumps", "width", "thickness")),
                                   ("tails", TAIL_FIELDS, ("path", "radius", "clumps", "width", "thickness"))):
        for spec in style.get(kind, []):
            unknown = set(spec) - fields
            if unknown:
                fail(f"{style['id']}: a {kind[:-1]} has no {', '.join(sorted(unknown))}")
            missing = [field for field in required if field not in spec]
            if missing:
                fail(f"{style['id']}: a {kind[:-1]} needs {', '.join(missing)}")
            unknown = set(spec.get("tie") or {}) - TIE_FIELDS if kind != "braids" else set()
            if unknown:
                fail(f"{style['id']}: a {kind[:-1]}'s tie has no {', '.join(sorted(unknown))}")
            if kind != "braids" and spec.get("tie") and "radius" not in spec["tie"]:
                fail(f"{style['id']}: a {kind[:-1]}'s tie needs a radius")


def mirrored(point):
    """[point] (a curve's, on the head or hanging free) mirrored to the
    character's other side."""
    if point[0] == "p":
        return ["p", -point[1]] + list(point[2:])
    return [-point[0]] + list(point[1:])


def braid_specs(style):
    """[style]'s braids, each with "mirror" followed by its mirror image
    (#221: twin braids), in the order they are made."""
    specs = []
    for spec in style.get("braids", []):
        specs.append(spec)
        if spec.get("mirror"):
            specs.append(dict(spec, path=[mirrored(point) for point in spec["path"]]))
    return specs


def subdivisions_of(cap, index, lod):
    """How finely a cap ([cap], hair_scalp.cap_of()) is made at level of
    detail [index] ([lod], one of LODS): its "subdivisions" there, or the
    LOD's."""
    return lod["cap"] if cap["subdivisions"] is None else cap["subdivisions"][index]


def cap_clearance(cap, rest):
    """How far (metres) the scalp cap [cap] (a hair_scalp.Piece) lies off
    the skin of [rest] (a Rest) at least, where it is as solid as it gets,
    at its faces' middles (#222): the cap's faces are flat, and at the
    coarsest cap one sagged to 0.07 mm under the skin behind the ear, which
    showed through a gap between the clumps. Since #223 the cap is made
    finer wherever they would lie less than its LOD's "clear" off it."""
    solid = cap.cover >= cap.cover.max() - 0.01
    faces = [list(face) for face in cap.faces if solid[list(face)].all()]
    if not faces:
        return None
    depth, _ = rest.depth(numpy.array([cap.vertices[face].mean(axis=0) for face in faces]))
    return float(depth.min())


def sculpt(style, rest):
    """[style] (hair_scalp.load_style()) on [rest] (a Rest), at each of LODS:
    one mesh object per level of detail, named <id>, <id>_lod1 and so on, of
    the strand material, in the neutral body's space. Returns them, how
    many clumps the layers, buns and tails have, each level's anchors
    (hair_scalp.Piece: {"anchors", "roots": (n, 3) arrays, "hang": (n,)},
    in the order of its vertices), and
    how far LOD0's scalp cap lies off the skin at least (cap_clearance(); a
    beard's: None)."""
    check(style)
    rng = numpy.random.default_rng(style.get("seed", 0))
    layers = [layer_clumps(layer, rng, rest) for layer in style.get("layers", [])]
    braids = [Braid(spec, rng, rest) for spec in braid_specs(style)]
    gathered = [Bun(spec, rng, rest) for spec in style.get("buns", [])] + \
        [Tail(spec, rng, rest) for spec in style.get("tails", [])]
    # Layer by layer, under to over, and in each, the clumps that stand
    # further off over those that lie closer; then the buns and tails, over
    # the hair gathered into them.
    order = [clump for clumps in layers for clump in sorted(clumps, key=lambda c: c.rank)]
    order += [clump for mass in gathered for clump in mass.clumps]
    settle(order + [clump for braid in braids for clump in braid.tail], rest)
    lods, anchors = [], []
    clear = None
    limit = None
    if style.get("kind", "hair") == "beard":
        def limit(points):
            towards = points - rest.frame.centre
            return hair_scalp.edge_cover(style, towards / numpy.linalg.norm(towards, axis=1, keepdims=True))
    for i, lod in enumerate(LODS):
        if style.get("kind", "hair") == "beard":
            parts = [hair_scalp.skin_cap(style, rest.frame, CAP_OCCLUSION, lod["skin"], lod.get("skin_refine", 0))]
        else:
            cap = hair_scalp.cap_of(style)
            parts = [hair_scalp.scalp_cap(style, rest.body, None, CAP_OCCLUSION * cap["tone"], True,
                                          subdivisions_of(cap, i, lod), lod.get("refine", 0), cap, lod.get("clear"))]
            if i == 0:
                clear = cap_clearance(parts[0], rest)
            if "stubble" in style:
                stubble = hair_scalp.cap_of(style, "stubble")
                parts.append(hair_scalp.stubble_cap(style, rest.body, CAP_OCCLUSION, subdivisions_of(stubble, i, lod),
                                                    lod.get("refine", 0), lod.get("clear")))
        for clumps in layers:
            parts += [clump.mesh(lod, limit) for clump in clumps[::lod["keep"]]]
        for braid in braids:
            parts += braid.meshes(lod)
        for mass in gathered:
            parts += mass.meshes(lod)
        lods.append(hair_scalp.build_object(style["id"] + (f"_lod{i}" if i else ""), parts))
        anchors.append({key: numpy.concatenate([getattr(part, key) for part in parts])
                        for key in ("anchors", "hang", "roots")})
    return lods, sum(len(clumps) for clumps in layers) + sum(len(mass.clumps) for mass in gathered), anchors, clear
