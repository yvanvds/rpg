"""The form that shows through the skin of the base body, for tools/blender/build_skin.py: muscles, and
bones and sinews, each as relief in metres on the neutral body (skin_surface.py). The game shows as much of
each as the character's muscle and weight ask for (CharacterSkin), over the shape, which is not changed.

It is sculpted here in numbers, as places on the body: on the trunk seen from the front or the back
(x to the side, y up, both sides alike), and on a limb round the line between two joints (how far along, and how
far round: 0 degrees to the outside, 90 to the front, 180 to the inside). To that comes what MakeHuman's own strong,
lean body has more of than its surroundings.

What underwear covers stays plain: no form there beyond the broad ones of the chest and the hips
(PLAIN_CALM).
"""

import numpy

# The body whose own form is made clearer, and by how much (share of what sets a place apart from the
# mean over SOFTENED steps round it); CALMED steps take the mesh's own facets out first.
STRONG = {"muscle_pos": 1.0, "weight_neg": 0.6, "masculinity_pos": 0.7}
OWN_SHARE = 0.35
OWN_MOST = 0.004
SOFTENED = 14
CALMED = 2
# No relief within this many times the radius of the places that build_base_body.PLAIN makes plain.
PLAIN_CALM = 2.2
# How far all of it is smoothed, in pixels (a standard deviation).
SMOOTHED = 2.0


def ramp(values, low, high):
    share = numpy.clip((values - low) / (high - low), 0.0, 1.0)
    return share * share * (3.0 - 2.0 * share)


def to_line(at, line):
    """How far the places [at] are from a [line] of points, and how far along it (0 to 1) the nearest is."""
    line = numpy.asarray(line, dtype=float)
    lengths = numpy.linalg.norm(numpy.diff(line, axis=0), axis=1)
    before = numpy.concatenate([[0.0], numpy.cumsum(lengths)])
    best = numpy.full(len(at), numpy.inf)
    along = numpy.zeros(len(at))
    for start, end, length, done in zip(line, line[1:], lengths, before):
        way = (end - start) / length
        share = numpy.clip((at - start) @ way, 0.0, length)
        far = numpy.linalg.norm(at - start - share[:, None] * way, axis=1)
        near = far < best
        best[near] = far[near]
        along[near] = (done + share[near]) / before[-1]
    return best, along


def ridge(at, line, width, height, ends=0.12):
    """A ridge along [line], [height] metres high (a groove when below 0), that fades over the share [ends]
    at each end."""
    far, along = to_line(at, line)
    fade = ramp(along, 0.0, ends) * (1.0 - ramp(along, 1.0 - ends, 1.0)) if ends > 0.0 else 1.0
    return height * numpy.exp(-(far / width) ** 2) * fade


def bump(at, place, width, height):
    return height * numpy.exp(-((numpy.linalg.norm(at - numpy.asarray(place, dtype=float), axis=1) / width) ** 2))


def belly(at, outline, height, edge, soft=0.004):
    """A muscle with this [outline]: [height] metres high, and rounded off over [edge] metres at its border, so
    that two side by side have a groove between them. The outline's corners are rounded by [soft]."""
    outline = numpy.asarray(outline, dtype=float)
    after = numpy.roll(outline, -1, axis=0)
    inside = numpy.zeros(len(at), dtype=bool)
    near = numpy.zeros(len(at))
    nearest = numpy.full(len(at), numpy.inf)
    blend = 0.3 * edge
    for start, end in zip(outline, after):
        crosses = (start[1] > at[:, 1]) != (end[1] > at[:, 1])
        with numpy.errstate(divide="ignore", invalid="ignore"):
            inside ^= crosses & (at[:, 0] < (end[0] - start[0]) * (at[:, 1] - start[1]) / (end[1] - start[1]) + start[0])
        far = to_line(at, [start, end])[0]
        nearest = numpy.minimum(nearest, far)
        # The distances to all sides count, the nearest most, so there is no fold along the middle.
        near += numpy.exp(-far / blend)
    depth = numpy.where(inside, -blend * numpy.log(numpy.maximum(near, 1e-30)), -nearest)
    depth = soft * numpy.logaddexp(0.0, depth / soft)
    return height * numpy.sin(numpy.pi / 2.0 * numpy.clip(depth / edge, 0.0, 1.0))


class Limb:
    """Places round the line from joint [start] to joint [end]."""

    def __init__(self, points, start, end, outside, front=(0.0, 0.0, 1.0)):
        self.start = start
        self.length = numpy.linalg.norm(end - start)
        self.way = (end - start) / self.length
        outside = numpy.asarray(outside, dtype=float)
        outside = outside - self.way * (outside @ self.way)
        self.outside = outside / numpy.linalg.norm(outside)
        self.front = numpy.cross(self.way, self.outside)
        self.front *= numpy.sign(self.front @ numpy.asarray(front, dtype=float))
        off = points - start
        self.along = off @ self.way
        self.round = numpy.degrees(numpy.arctan2(off @ self.front, off @ self.outside))

    def at(self, middle, radius):
        """The places unrolled round [middle] degrees, for a limb [radius] metres thick: (metres round,
        metres along)."""
        turned = (self.round - middle + 180.0) % 360.0 - 180.0
        return numpy.stack([numpy.radians(turned) * radius, self.along], axis=-1)

    def outline(self, middle, radius, corners):
        """[corners], (share along, degrees round), in the same."""
        return [(numpy.radians(degrees - middle) * radius, share * self.length) for share, degrees in corners]

    def belly(self, corners, radius, height, edge, soft=0.004):
        middle = sum(degrees for _, degrees in corners) / len(corners)
        return belly(self.at(middle, radius), self.outline(middle, radius, corners), height, edge, soft)

    def ridge(self, corners, radius, width, height, ends=0.12):
        middle = sum(degrees for _, degrees in corners) / len(corners)
        return ridge(self.at(middle, radius), self.outline(middle, radius, corners), width, height, ends)


class Form:
    """The relief of [pixels] (skin_surface.Pixels): .muscle and .bone, in metres."""

    def __init__(self, pixels, plain):
        self.pixels = pixels
        body = pixels.body
        zones = numpy.floor(body.shade[:, 3] * 16.0).astype(int)
        names = ("head", "face", "ears", "neck", "torso", "hips", "shoulders", "upper_arms", "forearms",
                 "hands", "thighs", "shins", "feet")

        def zone(*which, steps=5):
            """How much each pixel is in these zones, with a soft border."""
            there = numpy.isin(zones, [names.index(name) for name in which]).astype(float)
            return numpy.clip(pixels.of(body.spread(there, steps), clamped=True), 0.0, 1.0)

        self.zone = zone
        # Both sides are alike, so all is made for the left.
        self.points = pixels.points.copy()
        self.points[:, 0] = numpy.abs(self.points[:, 0])
        self.normals = pixels.normals.copy()
        self.normals[:, 0] *= numpy.where(pixels.points[:, 0] < 0.0, -1.0, 1.0)
        self.flat = self.points[:, :2]
        self.joints = body.joints
        self.muscle = numpy.zeros(len(self.points))
        self.bone = numpy.zeros(len(self.points))
        self._own(body)
        self._front()
        self._back()
        self._neck()
        self._arms()
        self._legs()
        self._feet()
        calm = numpy.ones(len(self.points))
        for (x, y, z), radius in plain:
            # From Blender's axes.
            far = numpy.linalg.norm(self.points - numpy.array([abs(x), z, -y]), axis=1)
            calm *= ramp(far, 0.8 * radius, PLAIN_CALM * radius)
        self.muscle *= calm
        self.bone *= calm
        # The face has its form in its shape.
        skin = 1.0 - zone("face", "ears", steps=1)
        self.muscle *= skin
        self.bone *= skin
        self.muscle = pixels.blurred(self.muscle, SMOOTHED)
        self.bone = pixels.blurred(self.bone, SMOOTHED)
        # The sinews and the veins are thinner than that.
        self._hands()

    def _own(self, body):
        """What MakeHuman's strong body has."""
        points = body.spread(body.points + body.moves(**STRONG), CALMED)
        height = ((points - body.spread(points, SOFTENED)) * body.normals_of(points)).sum(axis=1)
        height -= body.spread(height, 3 * SOFTENED)
        height = OWN_MOST * numpy.tanh(height * OWN_SHARE / OWN_MOST)
        there = self.zone("torso", "shoulders", "upper_arms", "forearms", "thighs", "shins")
        self.muscle += self.pixels.smooth(height) * there

    def _front(self):
        at = self.flat
        trunk = self.zone("torso", "hips", "neck") * ramp(self.normals[:, 2], -0.15, 0.35)
        chest = self.zone("torso", "shoulders", "neck") * ramp(self.normals[:, 2], -0.1, 0.3)
        muscle = numpy.zeros(len(at))
        # The chest: two broad plates, that meet at the breastbone and run out to the arm. Lower down they are
        # as the shape has them.
        muscle += belly(at, [(0.008, 1.445), (0.06, 1.458), (0.125, 1.450), (0.172, 1.415), (0.165, 1.372),
                             (0.150, 1.325), (0.110, 1.290), (0.055, 1.280), (0.014, 1.300)], 0.0065, 0.038, 0.006) * ramp(at[:, 1], 1.330, 1.415)
        muscle += ridge(at, [(0.0, 1.455), (0.0, 1.28)], 0.010, -0.0022)
        # The belly's straight muscle, in three pairs, and what is beside it.
        for low, high, wide in ((1.178, 1.232, 0.060), (1.128, 1.174, 0.062), (1.045, 1.124, 0.058)):
            muscle += belly(at, [(0.004, low), (wide - 0.004, low + 0.002), (wide, high - 0.006), (0.008, high)],
                            0.0042, 0.017)
        muscle += ridge(at, [(0.0, 1.25), (0.0, 1.13), (0.0, 1.06)], 0.007, -0.0016, 0.2)
        muscle += belly(at, [(0.072, 1.225), (0.118, 1.250), (0.175, 1.200), (0.175, 1.060), (0.110, 1.022),
                             (0.070, 1.060)], 0.0040, 0.034, 0.006)
        self.muscle += muscle * trunk * ramp(at[:, 1], 0.99, 1.04)
        # The collarbone, with the hollows above and below it, and the notch between the two.
        bone = ridge(at, [(0.020, 1.465), (0.050, 1.468), (0.085, 1.474), (0.125, 1.484), (0.165, 1.482)], 0.0095, 0.0048, 0.16)
        bone += ridge(at, [(0.045, 1.490), (0.075, 1.497), (0.105, 1.502)], 0.015, -0.0036, 0.3)
        bone += ridge(at, [(0.060, 1.448), (0.105, 1.457), (0.140, 1.455)], 0.013, -0.0028, 0.3)
        bone += bump(at, (0.0, 1.468), 0.012, -0.0045)
        # The breastbone, the ribs beside it, the arch under them and the hip bone.
        for step in range(4):
            y = 1.430 - 0.027 * step
            bone += ridge(at, [(0.018, y), (0.055, y + 0.004), (0.100, y - 0.004)], 0.0075, 0.0011, 0.35)
        bone += ridge(at, [(0.004, 1.250), (0.045, 1.222), (0.085, 1.172), (0.118, 1.128), (0.150, 1.120)], 0.011, 0.0030, 0.2)
        bone += ridge(at, [(0.155, 1.040), (0.128, 1.020), (0.108, 0.985)], 0.014, 0.0035, 0.35)
        self.bone += bone * chest
        self._ribs()

    def _ribs(self):
        """The ribs of the flank, which run down to the front, on a line round the trunk."""
        points = self.points
        round_to = numpy.degrees(numpy.arctan2(points[:, 2] - 0.03, points[:, 0]))
        where = self.zone("torso") * ramp(round_to, -50.0, -5.0) * (1.0 - ramp(round_to, 30.0, 62.0))
        height = points[:, 1] + numpy.clip(round_to, -65.0, 66.0) * 0.00062
        where *= ramp(height, 1.105, 1.150) * (1.0 - ramp(height, 1.30, 1.36))
        wave = numpy.cos((height - 1.12) / 0.0275 * 2.0 * numpy.pi)
        # Clear on the side, and lost under what lies over them behind, in front and lower down.
        self.bone += where * wave * (0.00075 + 0.0002 * numpy.sin(height * 71.0 + round_to * 0.05))
        # The saw's teeth: the muscle on the ribs, before the back's.
        teeth = ramp(round_to, -8.0, 8.0) * (1.0 - ramp(round_to, 24.0, 42.0)) * ramp(height, 1.15, 1.18) \
            * (1.0 - ramp(height, 1.28, 1.32))
        self.muscle += self.zone("torso") * teeth * 0.0010 * numpy.cos((height - 1.12) / 0.0275 * 2.0 * numpy.pi + 0.8)

    def _back(self):
        at = self.flat
        behind = 1.0 - ramp(self.normals[:, 2], -0.35, 0.12)
        trunk = self.zone("torso", "hips", "neck") * behind
        back = self.zone("torso", "shoulders", "neck") * behind
        muscle = numpy.zeros(len(at))
        # The two long muscles beside the spine, and its furrow.
        muscle += belly(at, [(0.007, 1.33), (0.030, 1.30), (0.050, 1.16), (0.056, 1.06), (0.040, 0.985), (0.007, 0.985)],
                        0.0042, 0.030, 0.006)
        muscle += ridge(at, [(0.0, 1.47), (0.0, 1.35), (0.0, 1.10), (0.0, 0.98)], 0.011, -0.0022, 0.15)
        # The hood: from the neck to the shoulder and down to a point on the spine.
        muscle += belly(at, [(0.004, 1.60), (0.040, 1.56), (0.075, 1.510), (0.155, 1.490), (0.150, 1.468), (0.095, 1.440),
                             (0.055, 1.380), (0.030, 1.300), (0.004, 1.225)], 0.0042, 0.026, 0.005)
        # On the shoulder blade, and below it the broad one of the back.
        muscle += belly(at, [(0.082, 1.432), (0.150, 1.452), (0.178, 1.425), (0.165, 1.392), (0.105, 1.350), (0.076, 1.375)],
                        0.0046, 0.024, 0.005)
        muscle += belly(at, [(0.110, 1.345), (0.170, 1.385), (0.190, 1.350), (0.160, 1.318), (0.118, 1.318)], 0.0036, 0.016)
        muscle += belly(at, [(0.036, 1.285), (0.095, 1.318), (0.175, 1.315), (0.195, 1.250), (0.150, 1.130), (0.085, 1.065),
                             (0.060, 1.100), (0.056, 1.200)], 0.0052, 0.034, 0.006)
        self.muscle += muscle * trunk
        # The shoulder blade: its spine, its inner edge and its lower corner, with a hollow along them.
        bone = ridge(at, [(0.072, 1.425), (0.105, 1.445), (0.150, 1.468), (0.172, 1.474)], 0.0115, 0.0034, 0.3)
        bone += ridge(at, [(0.068, 1.440), (0.069, 1.395), (0.078, 1.350), (0.094, 1.318), (0.112, 1.325)], 0.0120, 0.0042, 0.25)
        bone += ridge(at, [(0.050, 1.440), (0.050, 1.395), (0.058, 1.345), (0.078, 1.300)], 0.012, -0.0030, 0.3)
        # The knobs of the spine, clearest at the neck.
        for knob in range(17):
            y = 1.515 - 0.0315 * knob
            bone += bump(at * [1.0, 0.8], (0.0, y * 0.8), 0.0085, 0.0030 if knob < 2 else 0.0017)
        self.bone += bone * back

    def _neck(self):
        neck = self.zone("neck", "torso", "head", steps=3) * ramp(self.points[:, 1], 1.44, 1.47)
        # From the notch and the collarbone to behind the ear.
        far, along = to_line(self.points, [(0.010, 1.470, 0.085), (0.030, 1.520, 0.075), (0.056, 1.580, 0.035), (0.064, 1.628, 0.010)])
        cord = numpy.exp(-(far / 0.0105) ** 2) * ramp(along, 0.0, 0.1) * (1.0 - ramp(along, 0.72, 1.0))
        self.muscle += neck * cord * 0.0034
        self.bone += neck * cord * 0.0024
        far = to_line(self.points, [(0.0, 1.545, 0.090), (0.0, 1.500, 0.073)])[0]
        self.bone += neck * numpy.exp(-(far / 0.009) ** 2) * 0.0016
        far = to_line(self.points, [(0.020, 1.535, 0.080), (0.016, 1.490, 0.078)])[0]
        self.bone -= neck * numpy.exp(-(far / 0.008) ** 2) * 0.0014

    def _arms(self):
        joints = self.joints
        shoulder, elbow, wrist = joints["upperarm_l"], joints["lowerarm_l"], joints["hand_l"]
        arm = Limb(self.points, shoulder, elbow, (1.0, 1.0, 0.0))
        upper = self.zone("shoulders", "upper_arms", "forearms", "torso", steps=6) \
            * ramp(self.points[:, 0], 0.125, 0.165) * (1.0 - ramp(arm.along / arm.length, 1.0, 1.12))
        thick = 0.052
        muscle = numpy.zeros(len(self.points))
        # The shoulder's cap, of three parts, that ends in a point on the arm.
        cap = ramp(arm.along / arm.length, -0.55, -0.35)
        muscle += cap * arm.belly([(-0.35, 28), (-0.30, 72), (0.05, 82), (0.35, 52), (0.60, 16), (0.30, 22)], thick * 1.2, 0.0058, 0.022, 0.005)
        muscle += cap * arm.belly([(-0.30, -22), (-0.35, 25), (0.28, 20), (0.60, 10), (0.30, -10)], thick * 1.2, 0.0056, 0.022, 0.005)
        muscle += cap * arm.belly([(-0.25, -78), (-0.35, -26), (0.28, -14), (0.60, 4), (0.32, -48), (0.05, -72)], thick * 1.2, 0.0058, 0.022, 0.005)
        # The flexor, in front, and the one that comes out under it.
        muscle += arm.belly([(0.26, 92), (0.36, 66), (0.62, 62), (0.88, 78), (0.98, 100), (0.88, 124), (0.60, 138), (0.36, 122)],
                            thick, 0.0075, 0.026, 0.005)
        muscle += arm.belly([(0.52, 36), (0.60, 54), (0.86, 70), (1.0, 64), (0.90, 30), (0.70, 26)], thick, 0.0034, 0.015)
        # The three heads of the extensor, behind, and the flat of its tendon.
        muscle += arm.belly([(0.16, -30), (0.30, -6), (0.52, 6), (0.68, -14), (0.72, -44), (0.52, -66), (0.28, -64)], thick, 0.0060, 0.020, 0.005)
        muscle += arm.belly([(0.10, -92), (0.28, -72), (0.55, -76), (0.70, -112), (0.66, -152), (0.40, -164), (0.15, -140)], thick, 0.0064, 0.024, 0.005)
        muscle += arm.belly([(0.68, -122), (0.76, -106), (0.93, -118), (0.92, -156), (0.74, -164)], thick, 0.0034, 0.014)
        muscle += arm.ridge([(0.62, -72), (0.80, -84), (0.97, -92)], thick, 0.013, -0.0022, 0.25)
        self.muscle += muscle * upper

        fore = Limb(self.points, elbow, wrist, (1.0, 1.0, 0.0), (0.0, 1.0, 1.0))
        self.fore = fore
        lower = self.zone("forearms", "upper_arms", steps=5) * ramp(fore.along / fore.length, -0.22, -0.02)
        thick = 0.040
        muscle = numpy.zeros(len(self.points))
        # The one along the thumb's side starts above the elbow; then the flexors and the extensors.
        muscle += fore.belly([(-0.14, 52), (0.0, 34), (0.30, 40), (0.60, 74), (0.55, 92), (0.25, 92), (0.02, 82)], thick, 0.0058, 0.020, 0.004)
        muscle += fore.belly([(0.02, 108), (0.22, 98), (0.55, 104), (0.68, 124), (0.40, 158), (0.10, 172), (0.0, 140)], thick, 0.0052, 0.022, 0.004)
        muscle += fore.belly([(0.05, 180), (0.35, 164), (0.62, 160), (0.60, 196), (0.30, 222), (0.05, 214)], thick, 0.0044, 0.020, 0.004)
        muscle += fore.belly([(0.02, 24), (0.28, 32), (0.60, 50), (0.62, 28), (0.35, 2), (0.05, -8)], thick, 0.0050, 0.017, 0.004)
        muscle += fore.belly([(0.05, -16), (0.35, -6), (0.62, 18), (0.60, -14), (0.30, -46), (0.05, -44)], thick, 0.0044, 0.016, 0.004)
        for line in ([(0.55, 118), (0.80, 112), (1.02, 108)], [(0.58, 138), (0.82, 128), (1.02, 124)]):
            muscle += fore.ridge(line, 0.027, 0.0036, 0.0016, 0.2)
        self.muscle += muscle * lower

        # The elbow's point, with a hollow to each side; the ulna's edge; and its knob at the wrist.
        points = self.points
        arm_back = -arm.front
        point = elbow + arm_back * 0.037 + arm.way * 0.004
        bone = bump(points, point, 0.0135, 0.0060)
        for side in (-1.0, 1.0):
            bone += bump(points, elbow + arm_back * 0.030 + arm.outside * 0.024 * side, 0.0115, -0.0036)
            bone += bump(points, elbow + arm_back * 0.006 + arm.outside * 0.040 * side, 0.0135, 0.0034)
        bone += fore.ridge([(0.06, -72), (0.40, -66), (0.75, -52), (0.98, -36)], 0.034, 0.0055, 0.0016, 0.15)
        self.bone += bone * self.zone("forearms", "upper_arms", "hands", steps=5)

    def _hands(self):
        joints = self.joints
        points = self.points
        wrist = joints["hand_l"]
        hand = self.zone("hands", "forearms", steps=4)
        # The back of the hand: which way it looks, from the line of the knuckles and the way to the fingers.
        middle = joints["middle_01_l"]
        across = joints["pinky_01_l"] - joints["index_01_l"]
        back = numpy.cross(middle - wrist, across)
        back /= numpy.linalg.norm(back)
        back *= numpy.sign(back @ (1.0, 0.6, 0.0))
        self.back_of_hand = back
        on_back = ramp(self.normals @ back, 0.15, 0.65)
        bone = numpy.zeros(len(points))
        self.knuckles = numpy.zeros(len(points))
        for finger in ("index", "middle", "ring", "pinky"):
            first, second, third = (joints[f"{finger}_0{part}_l"] for part in (1, 2, 3))
            small = 0.85 if finger == "pinky" else 1.0
            for joint, size, height in ((first, 0.0095, 0.0024), (second, 0.0068, 0.0010), (third, 0.0052, 0.0005)):
                # Its place on the skin of the back is a finger's half thickness above the joint.
                near = numpy.linalg.norm(points - joint - back * 0.009 * small, axis=1)
                there = numpy.exp(-(near / (size * small)) ** 2)
                bone += there * height
                self.knuckles = numpy.maximum(self.knuckles, there * on_back)
            # The sinew to the wrist.
            far, along = to_line(points - numpy.outer((points - wrist) @ back, back),
                                 numpy.array([first, wrist + (first - wrist) * 0.12])
                                 - numpy.outer((numpy.array([first, wrist + (first - wrist) * 0.12]) - wrist) @ back, back))
            bone += numpy.exp(-(far / 0.0030) ** 2) * (1.0 - ramp(along, 0.55, 1.0)) * ramp(along, 0.0, 0.1) * 0.0015
        for part, size, height in (("thumb_02_l", 0.0085, 0.0012), ("thumb_03_l", 0.0065, 0.0006)):
            near = numpy.linalg.norm(points - joints[part] - back * 0.008, axis=1)
            bone += numpy.exp(-(near / size) ** 2) * height
            self.knuckles = numpy.maximum(self.knuckles, numpy.exp(-(near / size) ** 2) * on_back)
        self.bone += bone * hand * on_back
        # The knob of the wrist, on the little finger's side.
        out = across / numpy.linalg.norm(across)
        knob = wrist - (middle - wrist) * 0.18 + back * 0.019 + out * 0.017
        self.bone += bump(points, knob, 0.0105, 0.0034) * hand
        # Veins, on the strong and the lean.
        veins = numpy.zeros(len(points))
        flat = numpy.stack([(points - wrist) @ out, (points - wrist) @ (middle - wrist) / numpy.linalg.norm(middle - wrist)], axis=-1)
        wander = numpy.stack([0.0010 * numpy.sin(flat[:, 1] * 130.0 + 1.0), 0.0 * flat[:, 1]], axis=-1)
        for line in ([(-0.016, 0.060), (-0.007, 0.040), (-0.012, 0.012), (-0.018, -0.015)],
                     [(0.004, 0.066), (-0.003, 0.050), (-0.007, 0.040)], [(0.020, 0.058), (0.012, 0.036), (0.013, 0.008), (0.006, -0.02)],
                     [(0.012, 0.036), (0.002, 0.026), (-0.009, 0.024)]):
            veins += ridge(flat + wander, line, 0.0021, 0.0011, 0.15)
        self.veins = numpy.clip(veins, 0.0, 0.0012) * hand * on_back
        fore = self.fore
        inner = numpy.zeros(len(points))
        for line in ([(-0.10, 96), (0.15, 104), (0.40, 92), (0.72, 104), (0.98, 88)], [(-0.05, 118), (0.12, 112), (0.30, 128), (0.62, 136), (0.95, 142)],
                     [(0.10, 60), (0.35, 50), (0.62, 62), (0.95, 50)]):
            inner += fore.ridge(line, 0.036, 0.0026, 0.0010, 0.2)
        inner *= self.zone("forearms", steps=3)
        self.veins += inner
        self.muscle += self.veins

    def _legs(self):
        joints = self.joints
        hip, knee, ankle = joints["thigh_l"], joints["calf_l"], joints["foot_l"]
        leg = Limb(self.points, hip, knee, (1.0, 0.0, 0.0))
        where = self.zone("thighs", "shins", "hips", steps=6) * ramp(leg.along / leg.length, 0.06, 0.22) \
            * (1.0 - ramp(leg.along / leg.length, 1.02, 1.12))
        thick = 0.080
        muscle = numpy.zeros(len(self.points))
        # In front: the straight one between the outer and the inner, whose drop hangs over the knee.
        muscle += leg.belly([(-0.05, 78), (0.10, 104), (0.45, 108), (0.80, 97), (0.86, 86), (0.60, 72), (0.20, 60)], thick, 0.0070, 0.032, 0.006)
        muscle += leg.belly([(0.08, 48), (0.45, 66), (0.78, 74), (0.90, 58), (0.84, 30), (0.45, 10), (0.10, 12)], thick, 0.0068, 0.030, 0.006)
        muscle += leg.belly([(0.42, 118), (0.70, 106), (0.88, 104), (0.985, 126), (0.96, 154), (0.78, 162), (0.52, 150)], thick * 0.9, 0.0082, 0.026, 0.006)
        # Inside, and behind: the two that part above the hollow of the knee.
        muscle += leg.belly([(0.02, 118), (0.30, 116), (0.52, 158), (0.62, 186), (0.30, 200), (0.05, 196)], thick, 0.0045, 0.034, 0.006)
        muscle += leg.belly([(0.12, -88), (0.50, -86), (0.90, -66), (1.0, -42), (0.86, -28), (0.45, -38), (0.12, -34)], thick, 0.0062, 0.030, 0.006)
        muscle += leg.belly([(0.12, -94), (0.50, -94), (0.88, -112), (1.0, -142), (0.86, -152), (0.45, -148), (0.12, -150)], thick, 0.0062, 0.030, 0.006)
        muscle += leg.ridge([(0.15, 0), (0.50, -8), (0.92, 4)], thick, 0.016, -0.0028, 0.2)
        self.muscle += muscle * where

        shin = Limb(self.points, knee, ankle, (1.0, 0.0, 0.0))
        where = self.zone("shins", "thighs", "feet", steps=5) * ramp(shin.along / shin.length, -0.06, 0.04)
        thick = 0.056
        muscle = numpy.zeros(len(self.points))
        muscle += shin.belly([(0.02, -96), (0.20, -96), (0.44, -104), (0.52, -130), (0.40, -162), (0.18, -178), (0.02, -150)], thick, 0.0078, 0.026, 0.005)
        muscle += shin.belly([(0.02, -88), (0.20, -88), (0.40, -80), (0.46, -58), (0.34, -30), (0.12, -22), (0.02, -44)], thick, 0.0070, 0.024, 0.005)
        muscle += shin.belly([(0.24, -22), (0.42, -34), (0.60, -48), (0.80, -66), (0.66, -26), (0.40, -8)], thick, 0.0034, 0.016)
        muscle += shin.belly([(0.05, 82), (0.30, 88), (0.62, 98), (0.55, 74), (0.30, 54), (0.06, 52)], thick, 0.0046, 0.016)
        muscle += shin.belly([(0.05, 44), (0.40, 46), (0.75, 52), (0.72, 20), (0.35, 2), (0.05, 8)], thick, 0.0036, 0.018)
        self.muscle += muscle * where
        # The knee's cap, the band under it to its knob on the shin, and the hollows beside them.
        points = self.points
        front = self.zone("shins", "thighs", steps=6)
        flat = points[:, :2]
        ahead = ramp(self.normals[:, 2], 0.0, 0.5)
        x, y = knee[0] + 0.004, knee[1] + 0.012
        bone = 0.0052 * (1.0 - ramp(numpy.linalg.norm((flat - (x, y)) * [1.0, 0.85], axis=1), 0.013, 0.029))
        bone += ridge(flat, [(x + 0.001, y - 0.024), (x + 0.003, y - 0.052)], 0.008, 0.0026, 0.2)
        bone += bump(flat, (x + 0.004, y - 0.063), 0.011, 0.0032)
        for side in (-1.0, 1.0):
            bone += bump(flat * [1.0, 0.7], (x + 0.024 * side, (y - 0.028) * 0.7), 0.011, -0.0032)
            bone += bump(flat * [1.0, 0.7], (x + 0.033 * side, (y + 0.012) * 0.7), 0.010, -0.0026)
        self.bone += bone * front * ahead
        # The hollow behind the knee is between two cords.
        behind = ramp(-self.normals[:, 2], 0.0, 0.5) * front
        cords = ridge(flat, [(knee[0] - 0.028, knee[1] + 0.085), (knee[0] - 0.036, knee[1] - 0.005)], 0.0095, 0.0026, 0.35)
        cords += ridge(flat, [(knee[0] + 0.022, knee[1] + 0.085), (knee[0] + 0.032, knee[1] + 0.0)], 0.0095, 0.0028, 0.35)
        cords += ridge(flat, [(knee[0] - 0.004, knee[1] + 0.055), (knee[0] - 0.002, knee[1] - 0.020)], 0.017, -0.0030, 0.3)
        self.bone += cords * behind
        # The shin's edge, the heel's sinew with a hollow to each side, and the ankles.
        lower = self.zone("shins", "feet", steps=5)
        bone = shin.ridge([(0.14, 100), (0.45, 104), (0.80, 108), (0.95, 112)], 0.040, 0.0105, 0.0020, 0.25)
        bone += shin.ridge([(0.56, -96), (0.78, -92), (1.02, -90)], 0.036, 0.0100, 0.0044, 0.3)
        bone += shin.ridge([(0.66, -48), (0.98, -44)], 0.034, 0.0120, -0.0024, 0.35)
        bone += shin.ridge([(0.66, -140), (0.98, -142)], 0.034, 0.0120, -0.0024, 0.35)
        bone += bump(points, ankle + (0.037, -0.006, -0.008), 0.0145, 0.0052)
        bone += bump(points, ankle + (-0.033, 0.010, 0.006), 0.0155, 0.0048)
        self.bone += bone * lower

    def _feet(self):
        ankle, ball = self.joints["foot_l"], self.joints["ball_l"]
        foot = self.zone("feet", steps=3) * ramp(self.normals[:, 1], 0.1, 0.6)
        flat = self.points[:, [0, 2]]
        for x in (0.166, 0.184, 0.200, 0.215, 0.230):
            self.bone += foot * ridge(flat, [(x, ball[2] + 0.030), (x - 0.35 * (x - ankle[0]), ankle[2] + 0.055)], 0.0036, 0.0014, 0.25)

    def shade(self, height, sigma, depth):
        """How light a place is for its relief: 0.5 where it is as high as what is round it, less in a groove."""
        apart = height - self.pixels.blurred(height, sigma)
        return 0.5 + 0.5 * numpy.tanh(apart / depth)


class Tone:
    """Where the skin of [pixels] is redder, thinner, coarser or more in the sun: each 0 to 1. These come from
    the same places on the body as its form."""

    def __init__(self, form):
        pixels, points, joints = form.pixels, form.points, form.joints
        zone = form.zone
        face = zone("face", steps=2)

        def spot(place, size):
            return numpy.exp(-(numpy.linalg.norm((points - numpy.asarray(place)) / numpy.asarray(size), axis=1) ** 2))

        nose = spot((0.0, 1.640, 0.165), (0.017, 0.018, 0.020)) * face
        cheeks = spot((0.043, 1.640, 0.120), (0.021, 0.019, 0.030)) * face
        forehead = spot((0.0, 1.715, 0.140), (0.045, 0.026, 0.040)) * face
        chin = spot((0.0, 1.585, 0.150), (0.018, 0.014, 0.020)) * face
        ears = zone("ears", steps=1)
        hands = zone("hands", steps=2)
        # The finger past its knuckle, and its tip.
        fingers = numpy.zeros(len(points))
        tips = numpy.zeros(len(points))
        for finger in ("index", "middle", "ring", "pinky", "thumb"):
            first, second, third = (joints[f"{finger}_0{part}_l"] for part in (1, 2, 3))
            tip = third + (third - second) * 1.1
            far, along = to_line(points, [first, second, third, tip])
            near = 1.0 - ramp(far, 0.012, 0.018)
            fingers = numpy.maximum(fingers, near * ramp(along, 0.10 if finger != "thumb" else 0.35, 0.45))
            tips = numpy.maximum(tips, near * ramp(along, 0.75, 1.0))
        elbow = spot(joints["lowerarm_l"] + numpy.array([0.010, -0.010, -0.040]), 0.027)
        knee = spot(joints["calf_l"] + numpy.array([0.004, 0.008, 0.055]), (0.030, 0.036, 0.040))
        feet = zone("feet", steps=2)
        toes = feet * ramp(points[:, 2], 0.165, 0.20)
        heel = feet * (1.0 - ramp(points[:, 2], -0.030, 0.0)) * (1.0 - ramp(points[:, 1], 0.02, 0.06))
        self.blood = numpy.clip(0.85 * nose + 0.65 * cheeks + 0.8 * ears + 0.25 * chin + 0.75 * form.knuckles * hands
                                + 0.55 * tips * hands + 0.65 * elbow + 0.50 * knee + 0.55 * toes + 0.5 * heel, 0.0, 1.0)
        self.thin = numpy.clip(ears + 0.7 * fingers * hands + 0.35 * nose + 0.25 * toes, 0.0, 1.0)
        self.sun = numpy.clip(ramp(form.normals[:, 1], -0.1, 0.75) * zone("torso", "shoulders", "neck", "upper_arms", "forearms")
                              + 0.45 * zone("forearms", "face", "neck") + 0.7 * (nose + cheeks + forehead) + 0.5 * ears, 0.0, 1.0)
        # Elbows, knees, knuckles and heels are dry; the nose and the forehead a little oily.
        self.dry = numpy.clip(0.8 * elbow + 0.6 * knee + 0.5 * form.knuckles * hands + heel, 0.0, 1.0)
        self.oily = numpy.clip(0.9 * nose + 0.7 * forehead + 0.35 * chin + 0.3 * cheeks, 0.0, 1.0)
        # Pores: largest on the nose and the cheeks beside it.
        palm = hands * ramp(form.normals @ -form.back_of_hand, 0.1, 0.6)
        scalp = zone("head", steps=2)
        self.pores = numpy.clip(0.50 + 0.45 * face + 0.35 * (nose + cheeks) + 0.10 * forehead + 0.25 * self.dry
                                - 0.35 * palm - 0.35 * ears - 0.25 * scalp, 0.0, 1.0)
        self.veins = numpy.clip(form.veins / 0.0011, 0.0, 1.0)


def creases(form):
    """What is folded on everyone, as relief in metres: the navel, and the finger's joints."""
    points = form.points
    joints = form.joints
    front = form.zone("torso", "hips") * ramp(form.normals[:, 2], -0.15, 0.35)
    relief = (bump(form.flat, (0.0, 1.110), 0.0070, -0.0022) + bump(form.flat, (0.0, 1.110), 0.018, 0.0007)) * front
    hand = form.zone("hands", steps=2) * ramp(form.normals @ form.back_of_hand, 0.1, 0.5)
    for finger in ("index", "middle", "ring", "pinky"):
        for joint, before, size in ((2, 1, 0.0052), (3, 2, 0.0038)):
            here = joints[f"{finger}_0{joint}_l"]
            way = here - joints[f"{finger}_0{before}_l"]
            along = (points - here) @ (way / numpy.linalg.norm(way))
            near = numpy.linalg.norm(points - here, axis=1) < 0.018
            relief += hand * near * numpy.exp(-(along / size) ** 2) * 0.00022 * numpy.cos(along / 0.0026 * 2.0 * numpy.pi)
    return relief
