"""What one character's skin has and another's has not, for tools/blender/build_skin.py: freckles, moles, scars,
body hair and age (#360). All of it is laid down in space on the body (skin_surface.py), so it has no seams, and the game
shows as much of each as the character's sliders say (CharacterSkin).

A freckle, a hair and a mole each have a rank, 0 to 1, and one comes after the other as its slider goes up:
nothing moves. For freckles and hairs the rank is in how bright they are drawn, for moles in a map of its own.
What the drawers cover has no hair, freckles or moles (Covered). The chest has: not everybody wears a top (#373).
"""

import numpy

from skin_form import Limb, bump, ramp, ridge, to_line

# The scars, in the order of their numbers: SCARS in scripts/characters/character_skin.gd. Left and right are the
# character's own; x is above 0 on its left.
SCARS = ("scar_brow", "scar_nose", "scar_cheek", "scar_lip", "scar_throat", "scar_shoulder", "scar_side", "scar_back",
         "scar_forearm", "scar_hand", "scar_shin")
# How far round a scar and a mole their number goes, in metres: skin_where.png has large pixels.
SCAR_ROOM = 0.014
MOLE_ROOM = 0.010
# Where hair grows, by the number in skin_where.png, and from where freckles are the face's.
CHEST, ARMS, LEGS, FACE = 1, 2, 3, 4

FRECKLES_FACE = 1500
FRECKLES_BODY = 8000
MOLES = 90
HAIRS = {CHEST: 17000, ARMS: 10000, LEGS: 19000}
# A hair is drawn as dots this far apart, each as wide as this (metres): a real one is finer than a pixel.
HAIR_STEP = 0.0006
HAIR_WIDE = 0.00050


class Near:
    """Finds which of [points] are near others."""

    def __init__(self, points, cell):
        self.points = points
        self.cell = cell
        self.low = points.min(axis=0) - 2.0 * cell
        self.count = numpy.ceil((points.max(axis=0) - self.low) / cell).astype(numpy.int64) + 3
        keys = self._key(numpy.floor((points - self.low) / cell).astype(numpy.int64))
        self.order = numpy.argsort(keys, kind="stable")
        self.keys = keys[self.order]

    def _key(self, at):
        return (at[:, 0] * self.count[1] + at[:, 1]) * self.count[2] + at[:, 2]

    def pairs(self, places, radius):
        """(place, point, distance) for all that are at most [radius], which is no more than the cell, apart."""
        base = numpy.floor((places - self.low) / self.cell).astype(numpy.int64)
        found = []
        for x in (-1, 0, 1):
            for y in (-1, 0, 1):
                for z in (-1, 0, 1):
                    at = base + (x, y, z)
                    good = ((at >= 0) & (at < self.count)).all(axis=1)
                    key = self._key(at)
                    first = numpy.searchsorted(self.keys, key, "left")
                    many = numpy.where(good, numpy.searchsorted(self.keys, key, "right") - first, 0)
                    place = numpy.repeat(numpy.arange(len(places)), many)
                    step = numpy.arange(len(place)) - numpy.repeat(numpy.cumsum(many) - many, many)
                    point = self.order[first[place] + step]
                    far = numpy.linalg.norm(self.points[point] - places[place], axis=1)
                    keep = far <= radius
                    found.append((place[keep], point[keep], far[keep]))
        return tuple(numpy.concatenate(parts) for parts in zip(*found))

    def nearest(self, places, radius):
        """The nearest point to each of [places], or -1 when there is none within [radius]."""
        place, point, far = self.pairs(places, radius)
        order = numpy.lexsort((far, place))
        place, point = place[order], point[order]
        first = numpy.ones(len(place), dtype=bool)
        first[1:] = place[1:] != place[:-1]
        out = numpy.full(len(places), -1, dtype=numpy.int64)
        out[place[first]] = point[first]
        return out


def spread(rng, pixels, weights, count, apart=0.0):
    """[count] of the pixels, by chance, as many to a square metre as [weights] says and at least [apart] metres
    from one another."""
    # A pixel's part of the surface: they are not all as large.
    across, down = (numpy.stack(parts, axis=-1) for parts in zip(*(pixels._steps(pixels.points[:, i]) for i in range(3))))
    area = numpy.linalg.norm(numpy.cross(across, down), axis=1)
    chance = weights * area * pixels.inside[pixels.rows, pixels.columns]
    many = count if apart == 0.0 else 12 * count
    picked = rng.choice(len(chance), min(many, int((chance > 0.0).sum())), replace=False, p=chance / chance.sum())
    if apart == 0.0:
        return picked
    kept = []
    for one in picked:
        if len(kept) < count and all(numpy.linalg.norm(pixels.points[one] - pixels.points[other]) > apart for other in kept):
            kept.append(one)
    return numpy.array(kept)


def spots(pixels, near, middles, radii, heights, uneven):
    """Round spots on the skin, uneven at the edge as [uneven] (about -1 to 1, for each pixel) says: at each pixel the
    height of the highest."""
    out = numpy.zeros(len(pixels.points))
    place, point, far = near.pairs(pixels.points[middles], float(radii.max()) * 1.5)
    # Not through an ear or a lip to its other side.
    same = (pixels.normals[middles][place] * pixels.normals[point]).sum(axis=1) > 0.2
    place, point, far = place[same], point[same], far[same]
    share = far / (radii[place] * (1.0 + 0.45 * uneven[point]))
    numpy.maximum.at(out, point, heights[place] * (1.0 - ramp(share, 0.35, 1.0)))
    return out


class Covered:
    """How much of the skin is bare in linen drawers, 0 to 1 at each pixel: nothing grows or is painted under them."""

    # Their lowest and highest edge, on the body of build_skin.py's textures, in metres.
    DRAWERS = (0.766, 1.057)

    def __init__(self, form):
        height = form.points[:, 1]
        trunk = form.zone("torso", "hips", "thighs", "shoulders", steps=0) > 0.5
        low, high = self.DRAWERS
        within = ramp(height, low - 0.022, low - 0.004) * (1.0 - ramp(height, high + 0.004, high + 0.022))
        self.bare = numpy.where(trunk, 1.0 - within, 1.0)


class Marks:
    """The marks on the skin of [form] (skin_form.Form), at each of its pixels, which show [part] of the body's texture:
    (left, top, right, bottom) as shares. [noise](points, size, seed) is smooth
    noise in space, about -1 to 1. As in the game:

    .freckles: as high as each is, by its rank. .raised: moles and scars. .mole: the rank of the mole that is
    near, .scar the number of the scar, and .region where hair grows, or the face. And hair(): the hairs, by their
    rank."""

    def __init__(self, form, noise, part=(0.0, 0.0, 1.0, 1.0)):
        self.form = form
        self.pixels = form.pixels
        self.noise = noise
        self.near = Near(self.pixels.points, 0.004)
        self.bare = Covered(form).bare
        # Not in the mouth, whose lining is on the same texture.
        across = part[0] + self.pixels.columns / self.pixels.size * (part[2] - part[0])
        down = part[1] + self.pixels.rows / self.pixels.size * (part[3] - part[1])
        self.bare = self.bare * ~((down > 0.855) & (across > 0.755))
        self.region = self._region()
        self.scar, scars = self._scars()
        self.mole, moles = self._moles()
        self.raised = numpy.maximum(scars, moles)
        self.freckles = self._freckles()

    def _region(self):
        zone = self.form.zone
        points = self.form.points
        form_front = self.form.normals[:, 2]
        out = numpy.zeros(len(points), dtype=int)
        out[(zone("torso", "neck", steps=0) > 0.5) & (points[:, 0] < 0.165)] = CHEST
        out[zone("upper_arms", "forearms", "hands", "shoulders", steps=0) > 0.5] = ARMS
        out[zone("hips", "thighs", "shins", "feet", steps=0) > 0.5] = LEGS
        # Down to where the drawers begin, so that no hair ends at a line.
        out[(zone("hips", steps=0) > 0.5) & (points[:, 1] > 1.03) & (form_front > 0.0)] = CHEST
        out[zone("face", "ears", "head", steps=0) > 0.5] = FACE
        return out

    def _freckles(self):
        form, pixels, noise = self.form, self.pixels, self.noise
        rng = numpy.random.default_rng(360)
        points = form.points
        uneven = noise(pixels.points, 0.0016, 71)
        # In drifts, and not as if they were sown.
        drifts = 0.55 + 0.45 * noise(pixels.points, 0.011, 72) + 0.30 * noise(pixels.points, 0.035, 73)

        def spot(place, size):
            return numpy.exp(-(numpy.linalg.norm((points - numpy.asarray(place)) / numpy.asarray(size), axis=1) ** 2))

        face = form.zone("face", steps=1) * (0.12 + 1.0 * spot((0.030, 1.650, 0.130), (0.034, 0.016, 0.05))
                                             + 0.9 * spot((0.0, 1.655, 0.150), (0.016, 0.022, 0.05))
                                             + 0.35 * spot((0.0, 1.715, 0.130), (0.050, 0.020, 0.06)))
        # Hardly any on the lips and round the eyes.
        face *= 1.0 - spot((0.0, 1.600, 0.150), (0.030, 0.013, 0.05))
        face *= 1.0 - spot((0.035, 1.676, 0.120), (0.018, 0.009, 0.05))
        face *= ramp(points[:, 1], 1.560, 1.600)
        up = ramp(form.normals[:, 1], -0.5, 0.6)
        body = (form.zone("shoulders", steps=5) * (0.35 + 0.65 * up) + form.zone("torso", "neck", steps=5) * ramp(points[:, 1], 1.30, 1.45) * (0.25 + 0.6 * up)
                + form.zone("upper_arms", steps=5) * (0.12 + 0.30 * up) + form.zone("forearms", steps=5) * (0.10 + 0.35 * up)
                + 0.12 * form.zone("shins", "thighs", steps=5) * ramp(form.normals[:, 2], -0.2, 0.6)
                + 0.16 * form.zone("hands", steps=2) * ramp(form.normals @ form.back_of_hand, 0.2, 0.7))
        body *= ramp(points[:, 1], 0.10, 0.25)
        out = numpy.zeros(len(points))
        for weights, count, small, large in ((face, FRECKLES_FACE, 0.00055, 0.00150), (body, FRECKLES_BODY, 0.0008, 0.0022)):
            weights = weights * numpy.clip(drifts, 0.03, None) * self.bare
            middles = spread(rng, pixels, weights, count)
            # Few are large, and few are dark.
            radii = small + (large - small) * rng.random(len(middles)) ** 2.2
            heights = 0.10 + 0.90 * rng.random(len(middles)) ** 1.3
            out = numpy.maximum(out, spots(pixels, self.near, middles, radii, heights, uneven))
        return out

    def _moles(self):
        form, pixels = self.form, self.pixels
        rng = numpy.random.default_rng(361)
        points = form.points
        weights = (4.0 * form.zone("face", steps=1) * ramp(points[:, 1], 1.565, 1.59) + 3.0 * form.zone("neck", steps=2) + 1.3 * form.zone("torso", "shoulders")
                   + form.zone("upper_arms", "forearms") + 0.6 * form.zone("thighs", "shins"))
        weights *= self.bare > 0.95
        weights *= self.scar == 0
        # An eye, the lips and the nostrils keep theirs away.
        for place, size in (((0.035, 1.676, 0.120), 0.020), ((0.0, 1.600, 0.150), 0.026), ((0.0, 1.632, 0.160), 0.014)):
            weights *= numpy.linalg.norm(points - numpy.asarray(place), axis=1) > size
        middles = spread(rng, pixels, weights, MOLES, 2.2 * MOLE_ROOM)
        face = form.zone("face", "neck", steps=0)[middles] > 0.5
        radii = numpy.where(face, 0.0009, 0.0011) + numpy.where(face, 0.0008, 0.0016) * rng.random(len(middles)) ** 2
        raised = spots(pixels, self.near, middles, radii, numpy.ones(len(middles)), self.noise(pixels.points, 0.002, 74) * 0.5)
        # Evenly over the ranks, on the face as elsewhere.
        ranks = numpy.zeros(len(middles))
        for some in (face, ~face):
            ranks[some] = (rng.permutation(int(some.sum())) + 0.5) / max(int(some.sum()), 1)
        rank = numpy.zeros(len(points))
        rooms = Near(pixels.points, MOLE_ROOM)
        place, point, far = rooms.pairs(pixels.points[middles], MOLE_ROOM)
        # Beside a scar the mole itself is whole, and so is the scar.
        self.scar[point[far < 0.004]] = 0
        free = self.scar[point] == 0
        rank[point[free]] = ranks[place[free]]
        return rank, raised

    def _scars(self):
        """Each is a cut along a line, seen from the front, from behind or unrolled from a limb."""
        form, pixels, noise = self.form, self.pixels, self.noise
        points, normals, joints = pixels.points, pixels.normals, form.joints
        zone = lambda *names: form.zone(*names, steps=1)
        flat = points[:, :2]
        wander = numpy.stack([noise(points, 0.012, 80), noise(points, 0.012, 81)], axis=-1) * 0.0012
        uneven = 1.0 + 0.40 * noise(points, 0.0045, 82) + 0.20 * noise(points, 0.0018, 83)
        front = normals[:, 2] > 0.0
        head = zone("face", "head", "ears") > 0.2
        number = numpy.zeros(len(points), dtype=int)
        raised = numpy.zeros(len(points))

        def cut(name, at, line, wide, where, stitches=0.0):
            """A cut [wide] metres to each side in its middle, and thinner to its ends; with the marks of [stitches], this
            far apart."""
            far, along = to_line(at + wander, line)
            profile = numpy.sin(numpy.pi * numpy.clip(along * 0.94 + 0.03, 0.0, 1.0)) ** 0.6
            high = 1.0 - ramp(far / (wide * profile * uneven + 1e-6), 0.25, 1.15)
            if stitches > 0.0:
                length = numpy.linalg.norm(numpy.diff(numpy.asarray(line, dtype=float), axis=0), axis=1).sum()
                between = (along * length / stitches + 0.5) % 1.0 - 0.5
                across = numpy.exp(-(between * stitches / 0.0011) ** 2) * (1.0 - ramp(far, 0.0045, 0.0062))
                high = numpy.maximum(high, 0.6 * across * ramp(along, 0.03, 0.08) * (1.0 - ramp(along, 0.92, 0.97)))
            add(name, high * where, (far < wide + SCAR_ROOM) & where)

        def add(name, high, room):
            numpy.maximum(raised, high, out=raised)
            number[room & (number == 0)] = SCARS.index(name) + 1

        cut("scar_brow", flat, [(0.027, 1.728), (0.033, 1.710), (0.037, 1.689)], 0.0016, front & head & (points[:, 1] > 1.686))
        cut("scar_brow", flat, [(0.041, 1.664), (0.044, 1.652), (0.050, 1.638)], 0.0013, front & head & (points[:, 1] < 1.668))
        cut("scar_nose", flat, [(-0.024, 1.657), (-0.004, 1.662), (0.021, 1.655)], 0.0014, front & head)
        cut("scar_cheek", flat, [(-0.060, 1.654), (-0.050, 1.634), (-0.040, 1.618), (-0.036, 1.600)], 0.0019, front & head, 0.0075)
        cut("scar_lip", flat, [(0.013, 1.621), (0.014, 1.603), (0.019, 1.587), (0.017, 1.572)], 0.0015, front & head)
        neck = zone("neck", "torso") > 0.2
        cut("scar_throat", flat, [(-0.044, 1.535), (-0.018, 1.516), (0.012, 1.513), (0.034, 1.524)], 0.0021, front & neck & ~head)
        chest = (zone("torso", "shoulders", "neck") > 0.2) & front
        for step in range(3):
            aside = 0.021 * step
            cut("scar_shoulder", flat, [(0.092 + aside, 1.482 - 0.05 * aside), (0.112 + aside, 1.447), (0.122 + aside, 1.398 + 0.25 * aside)],
                0.0034 - 0.0005 * abs(step - 1), chest)
        trunk = zone("torso", "hips") > 0.2
        cut("scar_side", flat, [(-0.098, 1.192), (-0.086, 1.150), (-0.062, 1.112), (-0.040, 1.090)], 0.0033, trunk & front, 0.0110)
        behind = (zone("torso", "shoulders", "neck") > 0.2) & ~front
        cut("scar_back", flat, [(-0.135, 1.462), (-0.070, 1.437), (0.010, 1.412), (0.075, 1.400)], 0.0040, behind)
        cut("scar_back", flat, [(-0.060, 1.482), (0.010, 1.462), (0.085, 1.440), (0.130, 1.432)], 0.0032, behind)

        right = points * numpy.array([-1.0, 1.0, 1.0])
        there = points[:, 0] < 0.0
        fore = Limb(right, joints["lowerarm_l"], joints["hand_l"], (1.0, 1.0, 0.0), (0.0, 1.0, 1.0))
        cut("scar_forearm", fore.at(10.0, 0.038), fore.outline(10.0, 0.038, [(0.16, -18), (0.40, 6), (0.62, 24), (0.80, 30)]), 0.0034,
            there & (zone("forearms", "upper_arms") > 0.2) & (numpy.abs(fore.round - 10.0) < 80.0), 0.0130)
        shin = Limb(right, joints["calf_l"], joints["foot_l"], (1.0, 0.0, 0.0))
        cut("scar_shin", shin.at(75.0, 0.050), shin.outline(75.0, 0.050, [(0.24, 98), (0.36, 84), (0.50, 78), (0.58, 62)]), 0.0042,
            there & (zone("shins", "thighs") > 0.2) & (numpy.abs(shin.round - 75.0) < 80.0))
        # A burn: a patch of ridges with an uneven edge.
        middle = joints["hand_l"] * 0.42 + (joints["middle_01_l"] + joints["ring_01_l"]) * 0.29
        far = numpy.linalg.norm(points - middle - form.back_of_hand * 0.012, axis=1) / 0.024
        edge = far + 0.24 * noise(points, 0.012, 84) + 0.12 * noise(points, 0.005, 85)
        folds = 0.55 + 0.45 * noise(points * numpy.array([1.0, 0.45, 1.0]), 0.0042, 86)
        back = (points[:, 0] > 0.0) & (zone("hands", "forearms") > 0.2) & (form.normals @ form.back_of_hand > 0.05)
        add("scar_hand", (1.0 - ramp(edge, 0.70, 0.95)) * folds * back, (far * 0.024 < 0.024 + SCAR_ROOM) & back)
        return number, numpy.clip(raised, 0.0, 1.0)

    def hair(self):
        """Short hairs, each drawn along the skin the way it lies."""
        form, pixels, noise = self.form, self.pixels, self.noise
        points, normals = form.points, form.normals
        fore = form.fore
        arm = fore.along / fore.length
        outer = ramp(numpy.cos(numpy.radians(fore.round + 10.0)), -0.45, 0.55)
        back_of_hand = ramp(form.normals @ form.back_of_hand, 0.3, 0.8) * ramp(-numpy.linalg.norm(points - form.joints["hand_l"], axis=1), -0.075, -0.045)
        front = ramp(normals[:, 2], -0.1, 0.5)
        x, y = form.flat.T
        # Thickest on the breastbone, and lost towards the shoulder and the collarbone.
        # Under the breast it narrows to a line down the middle, which goes on over the belly.
        chest = numpy.exp(-(x / (0.024 + 0.051 * ramp(y, 1.215, 1.335))) ** 2 - (numpy.clip(y - 1.385, 0.0, None) / 0.042) ** 2)
        chest *= ramp(y, 1.150, 1.290)
        belly = (numpy.exp(-(x / 0.020) ** 2) + 0.38 * numpy.exp(-(((x - 0.02) / 0.065) ** 2 + ((y - 1.105) / 0.070) ** 2)))
        # Thinning out to the drawers, or it would end at a line without them.
        belly *= ramp(y, 1.058, 1.120) * (1.0 - ramp(y, 1.200, 1.290))
        density = {
            CHEST: numpy.maximum(chest, 0.8 * belly) * front,
            ARMS: (form.zone("forearms", steps=5) * (0.10 + 0.90 * outer) * (0.16 + 0.84 * ramp(arm, -0.05, 0.50)) * (1.0 - 0.55 * ramp(arm, 0.65, 1.0))
                   + 0.14 * form.zone("upper_arms", steps=5) * (0.2 + 0.8 * outer) + 0.16 * form.zone("hands", steps=2) * back_of_hand),
            LEGS: (form.zone("shins", steps=6) * (0.42 + 0.58 * front) * ramp(y, 0.075, 0.13)
                   + 0.42 * form.zone("thighs", steps=6) * (0.35 + 0.65 * front) * (1.0 - 0.75 * ramp(y, 0.55, 0.76))),
        }
        down = numpy.array([0.0, -1.0, 0.0])
        fall = numpy.repeat(down[None], len(points), axis=0)
        # On the breast it lies outwards and up, lower down towards the middle; on an arm along it, and round to its outside.
        away = numpy.stack([numpy.clip(x / 0.05, 0.0, 1.0), 0.75 - 6.0 * numpy.clip(numpy.abs(x), 0.0, 0.2), 0.0 * x], axis=-1)
        inward = numpy.stack([-numpy.clip(x / 0.04, 0.0, 1.0), -0.9 + 0.0 * x, 0.0 * x], axis=-1)
        flow = {
            CHEST: inward + (away - inward) * ramp(y, 1.25, 1.36)[:, None],
            ARMS: fore.way + 0.55 * numpy.cross(fore.way, normals),
            LEGS: fall + 0.30 * numpy.stack([ramp(x, 0.10, 0.22) - 0.3, 0.0 * x, -0.4 + 0.0 * x], axis=-1),
        }
        length = {CHEST: 0.0150, ARMS: 0.0145, LEGS: 0.0165}
        # Where the breast's hair, which lies up, meets the belly's, which lies down, it lies every way, or there is a parting.
        whorl = 1.8 * numpy.exp(-((y - 1.305) / 0.028) ** 2) * (self.region == CHEST)
        sides = numpy.where(pixels.points[:, 0] < 0.0, -1.0, 1.0)
        turned = noise(pixels.points, 0.012, 90) * 0.45
        patchy = numpy.clip(0.75 + 0.35 * noise(pixels.points, 0.018, 91), 0.2, None)
        out = numpy.zeros(len(points))
        rng = numpy.random.default_rng(362)
        near = Near(pixels.points, 0.0025)
        for region, weights in density.items():
            roots = spread(rng, pixels, weights * patchy * self.bare * (self.region == region), HAIRS[region])
            ranks = 0.12 + 0.88 * rng.random(len(roots))
            lengths = length[region] * (0.45 + 0.75 * rng.random(len(roots)))
            own = rng.normal(0.0, 0.36, len(roots)) + rng.normal(0.0, 0.7, len(roots)) * numpy.exp(-(x[roots] / 0.02) ** 2)
            own += rng.normal(0.0, 1.0, len(roots)) * whorl[roots]
            bend = rng.normal(0.0, 45.0, len(roots))
            at = roots.copy()
            place = pixels.points[roots].copy()
            for step in range(int(length[region] * 1.2 / HAIR_STEP)):
                gone = step * HAIR_STEP
                alive = (gone < lengths) & (at >= 0)
                alive[alive] &= (self.bare[at[alive]] > 0.02) & (self.region[at[alive]] == region)
                at = numpy.where(alive, at, -1)
                here = numpy.nonzero(alive)[0]
                if len(here) == 0:
                    break
                # Thinner to its end.
                strength = ranks[here] * (1.0 - 0.65 * (gone / lengths[here]) ** 2) * ramp(self.bare[at[here]], 0.0, 0.5)
                dot, pixel, far = near.pairs(place[here], 0.0014)
                numpy.maximum.at(out, pixel, strength[dot] * numpy.exp(-(far / HAIR_WIDE) ** 2))
                normal = pixels.normals[at[here]]
                way = flow[region][at[here]] * numpy.stack([sides[at[here]], 1.0 + 0.0 * here, 1.0 + 0.0 * here], axis=-1)
                way = way - normal * (way * normal).sum(axis=1, keepdims=True)
                way /= numpy.maximum(numpy.linalg.norm(way, axis=1, keepdims=True), 1e-9)
                angle = (turned[at[here]] + own[here] + bend[here] * gone)[:, None]
                way = way * numpy.cos(angle) + numpy.cross(normal, way) * numpy.sin(angle)
                place[here] += way * HAIR_STEP
                found = near.nearest(place[here], 0.0025)
                at[here] = found
                on = found >= 0
                # Back onto the skin.
                normal = pixels.normals[found[on]]
                off = ((place[here[on]] - pixels.points[found[on]]) * normal).sum(axis=1, keepdims=True)
                place[here[on]] -= normal * off
        return out


class Age:
    """The lines and folds of an old face and neck, and its spots, at the pixels of [form]: .relief in metres, and .spots,
    0 to 1. They are sculpted in numbers, like the muscles (skin_form.py): MakeHuman's old skins all have the
    wrinkles of one photograph."""

    def __init__(self, form, noise):
        pixels = form.pixels
        points = pixels.points
        wander = numpy.stack([noise(points, 0.014, 101), noise(points, 0.014, 102)], axis=-1) * 0.0011
        # Both sides are alike but for that and for how deep each is.
        flat = form.flat + wander
        uneven = 1.0 + 0.45 * noise(points, 0.011, 103)
        front = ramp(form.normals[:, 2], 0.0, 0.25)
        face = form.zone("face", steps=2) * front
        fine = numpy.zeros(len(points))
        x, y = form.flat.T

        def line(places, wide, deep, ends=0.25):
            return ridge(flat, places, wide, -deep, ends)

        # The forehead, and between the brows.
        across = numpy.stack([points[:, 0], points[:, 1]], axis=-1) + wander * 1.6
        for low, half, deep in ((1.7125, 0.036, 0.00060), (1.7225, 0.046, 0.00088), (1.7330, 0.042, 0.00074), (1.7440, 0.030, 0.00044)):
            fine += ridge(across, [(-half, low - 0.0035), (-0.018, low + 0.0012), (0.0, low - 0.0012), (0.020, low + 0.0014), (half, low - 0.0035)],
                          0.0016, -deep, 0.30)
        fine += line([(0.0075, 1.688), (0.0085, 1.697), (0.0072, 1.708)], 0.0012, 0.00032)
        fine += line([(0.000, 1.681), (0.006, 1.6815)], 0.0013, 0.00040)
        # From the corner of the eye, and under it.
        for places, deep in (([(0.0535, 1.680), (0.0590, 1.6855), (0.0660, 1.6920)], 0.00050), ([(0.0545, 1.6765), (0.0610, 1.6775), (0.0690, 1.6800)], 0.00055),
                             ([(0.0535, 1.6725), (0.0600, 1.6695), (0.0670, 1.6665)], 0.00050), ([(0.0500, 1.6680), (0.0560, 1.6630), (0.0620, 1.6570)], 0.00036)):
            fine += line(places, 0.0013, deep, 0.35)
        folds = line([(0.0165, 1.6665), (0.0240, 1.6600), (0.0350, 1.6565), (0.0460, 1.6600), (0.0530, 1.6660)], 0.0024, 0.00110)
        folds += ridge(flat, [(0.0200, 1.6680), (0.0300, 1.6630), (0.0400, 1.6625), (0.0490, 1.6670)], 0.0034, 0.00080, 0.3)
        fine += line([(0.0210, 1.6670), (0.0320, 1.6640), (0.0440, 1.6660)], 0.0010, 0.00022)
        # From the nose past the mouth, and from its corner down.
        folds += line([(0.0165, 1.6400), (0.0215, 1.6330), (0.0290, 1.6200), (0.0335, 1.6060), (0.0335, 1.5960)], 0.0026, 0.00170, 0.22)
        folds += ridge(flat, [(0.0250, 1.6370), (0.0340, 1.6230), (0.0400, 1.6070)], 0.0065, 0.00110, 0.35)
        folds += line([(0.0265, 1.6000), (0.0290, 1.5890), (0.0275, 1.5780)], 0.0022, 0.00100)
        folds += line([(-0.0010, 1.5835), (0.0080, 1.5830), (0.0150, 1.5860)], 0.0026, 0.00080, 0.3)
        # The hollow of the cheek, and what hangs beside the chin.
        folds += bump(flat, (0.052, 1.622), 0.016, -0.0022) + bump(flat, (0.040, 1.584), 0.011, 0.0018)
        for step in range(6):
            at = 0.0022 + 0.0036 * step
            fine += line([(at, 1.6135), (at * 1.05, 1.6190), (at * 1.10, 1.6235)], 0.0007, 0.00020, 0.4) * (0.6 + 0.4 * numpy.sin(step * 2.3))
        # Fine lines that cross, over the cheeks and the temples.
        crossed = numpy.zeros(len(points))
        for index, (along, wide) in enumerate((((1.0, 0.25), 0.0055), ((0.35, 1.0), 0.0060))):
            stretched = numpy.stack([points[:, 0] * along[0] + (points[:, 1]) * 0.4 * (1 - 2 * index), points[:, 1] * along[1], points[:, 2] * 0.5], axis=-1)
            crossed -= 1.0 - ramp(numpy.abs(noise(stretched, wide * 0.55, 110 + index)), 0.0, 0.22)
        cheek = ramp(x, 0.026, 0.045) * ramp(y, 1.575, 1.60) * (1.0 - ramp(y, 1.70, 1.73))
        fine += crossed * 0.000085 * cheek
        # The neck: rings round it and two cords.
        neck = form.zone("neck", "face", "torso", steps=3) * front * ramp(y, 1.478, 1.505) * (1.0 - ramp(y, 1.556, 1.570))
        rings = numpy.zeros(len(points))
        for low, deep in ((1.5490, 0.0009), (1.5345, 0.0012), (1.5180, 0.0009)):
            rings += numpy.exp(-((across[:, 1] - low - 6.0 * x * x) / 0.0019) ** 2) * -deep
        folds_neck = ridge(form.flat, [(0.014, 1.560), (0.018, 1.525), (0.020, 1.485)], 0.0050, 0.0022, 0.25)
        self.relief = pixels.blurred(face * (fine + folds) * uneven + neck * (rings * uneven + folds_neck + crossed * 0.00010), 0.8)
        rng = numpy.random.default_rng(365)
        middles = spread(rng, pixels, form.zone("face", steps=2) * (0.25 + ramp(y, 1.69, 1.72) + ramp(x, 0.045, 0.06)) * ramp(y, 1.58, 1.60), 70)
        self.spots = spots(pixels, Near(points, 0.008), middles, 0.0012 + 0.0036 * rng.random(len(middles)) ** 2,
                           0.35 + 0.65 * rng.random(len(middles)), noise(points, 0.0030, 104))
