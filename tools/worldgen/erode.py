"""Stream-power erosion with Landlab, which gives the coarse ground its detail
(build_ground.py; docs/design/world-building.md, "The detailed ground").

It goes from coarse to fine. The whole continent is eroded at 16 m and then at
8 m a pixel, which settles where the valleys are. A tile is cut out of that
with MARGIN metres of its surroundings, and eroded again at 4 m and 2 m; the
water that enters it from outside comes in where it does on the 8 m map. So a
tile needs the continent, but no other tile.

The rivers of the coarse map are given: their beds are cut first (waters.py),
and only where a river falls fast is its bed eroded further. The lakes and
their shores stay as they are.

The mountain ranges of the layout (World.ranges) are worn down much further than
the rest, into ridges and gullies, and lifted meanwhile, so that they keep their
height: as real ones are (#266). The tiles then add the small gullies and crags.
"""

import warnings

import numpy as np
from scipy import ndimage

import grids
import noise
import runoff
import waters

with warnings.catch_warnings():
    warnings.simplefilter("ignore")
    from landlab import RasterModelGrid
    from landlab.components import FastscapeEroder, FlowAccumulator, LinearDiffuser

COARSE = 16.0  # metres a pixel of the coarse map
CONTINENT = 8.0  # and of the eroded continent
TILE_STAGES = (4.0, 2.0)
PIXEL = TILE_STAGES[-1]  # and of the detailed ground
# Metres a pixel: (steps, erosion in all). The erosion is K times the time: a
# stream that drains A m2 and falls s metres a metre cuts about erosion * sqrt(A) * s.
STAGES = {16.0: (60, 0.16), 8.0: (16, 0.06), 4.0: (10, 0.04), 2.0: (8, 0.025)}
# The same for the torrents, which only the ranges have: they cut the gullies,
# and leave the ridges between them. One cuts about erosion * A ** TORRENT * s,
# so where it begins it cuts nearly as deep as farther down, and there are
# gullies up to the crest. **For craggier or smoother faces, change the last two.**
TORRENTS = {16.0: 36.0, 8.0: 10.0, 4.0: 2.5, 2.0: 1.2}
TORRENT = 0.25
# How much soil creeps down the slopes, in m2 over all steps of a stage: it
# rounds the crests over about its square root. Bare rock creeps far less.
CREEP = {16.0: 400.0, 8.0: 120.0, 4.0: 30.0, 2.0: 6.0}
# Tangents: slopes slide until they are about this steep, which differs from
# place to place (hard and soft rock), so that some stay cliffs.
STEEPEST = (0.52, 1.1)
# How much steeper than that a short slope can stand, which is what the fine
# stages add, and how much of the slide happens in one step.
SHORT = {16.0: 1.0, 8.0: 1.0, 4.0: 1.1, 2.0: 1.25}
SLIDE = {16.0: 0.5, 8.0: 0.5, 4.0: 0.25, 2.0: 0.15}
# In the ranges of a tile, which nothing lifts, what slides comes to rest about
# this many metres on: or whole mountains would slide down with their feet.
REST = 40.0
# In the ranges the rock differs over short distances too: by knots of about
# this many metres, and by tilted beds about this many metres thick, of which
# the hard ones are cliffs and the soft ones ledges. The second number is how much.
KNOTS = (90.0, 1.0)
BEDS = (36.0, 0.5)
# The highest peaks are of harder rock, or they would slide down to the height of
# the rest: how much harder, and from where to where, as shares of the highest.
PEAKS = (0.5, 0.7, 0.95)
CRAGS = 2.5  # how many times rougher a range is than other ground as steep, before the erosion
UNEVEN = 2.0  # how uneven the ground is for the water, against its fall over one pixel
TRENCH = 3.0  # metres: how much lower a river's bed counts for the water, so that it stays in it
# A hollow of the coarse map is filled to where it runs over, and rises this much
# (a tangent, FAN) away from there. What is left of it is drained through a cut
# in its rim, as deep as that: a gorge through a plain, with a scarp on both
# sides (#273). So only in the ranges is there a limit, of this many metres:
# their deep valleys stay, and the torrents open them.
HOLLOW, FAN = 15.0, 0.006
# The ranges are lifted while the continent is eroded, as much as it takes off:
# until the mean over about MASSIF metres is what it should be. That is the coarse
# map, with the ranges spread over FLANK metres, or their faces would be too
# steep to walk; but their crests, over about CRESTS metres, HIGHER times as high as
# they were, because the gullies lower the mean and not the crests; and nowhere
# more than SPREAD times as high as they were, or that would fill the valleys.
MASSIF, FLANK, CRESTS = 128.0, 160.0, 480.0
HIGHER, SPREAD = 1.12, 1.5
FOOT = (10.0, 130.0)  # metres that a range adds: from where it is lifted, and from where in full
MARGIN = 256.0  # metres round a tile that are eroded with it and thrown away


def _turned(x, z):
    """The places turned by 37 degrees: noise that lies along the pixels' own
    rows and columns shows them on a steep slope."""
    return 0.8 * x - 0.6 * z, 0.6 * x + 0.8 * z


class Erosion:
    """Erodes the coarse terrain.World [world], first the continent() and then
    each tile()."""

    def __init__(self, world):
        self.seed, self.sea_level = world.seed, world.sea_level
        self.size = world.layout["size"]
        self.waters = waters.Waters(world)
        coarse = grids.over_world(self.size, world.pixel)
        self._coarse = grids.Layer(coarse, world.height)
        slope = np.where(world.land, np.hypot(*np.gradient(world.height, world.pixel)), 0.0)
        slope = ndimage.gaussian_filter(slope, 96.0 / world.pixel)
        self._rough = grids.Layer(coarse, np.clip(0.012 + 0.16 * slope, 0.0, 0.1))  # metres high for each metre long
        self._soil = grids.Layer(coarse, np.where(world.height < world.layout["rock_above"], 1.0, 0.4))
        self._lift_to, self._ranges = (grids.Layer(coarse, layer) for layer in self._massifs(world))
        high = noise.smoothstep((world.height / world.height.max() - PEAKS[1]) / (PEAKS[2] - PEAKS[1]))
        self._peaks = grids.Layer(coarse, PEAKS[0] * ndimage.gaussian_filter(high, 64.0 / world.pixel))
        self._continent = None

    @staticmethod
    def _massifs(world):
        """(what the ground of the coarse map is lifted to, how much of a range
        each place is, 0 to 1)."""
        def smooth(layer, metres):
            return ndimage.gaussian_filter(layer, metres / world.pixel)

        def crests(layer):
            return smooth(ndimage.maximum_filter(layer, round(CRESTS / world.pixel) | 1), 0.4 * CRESTS)

        spread = smooth(world.ranges, FLANK)
        spread *= HIGHER * crests(world.ranges) / np.maximum(crests(spread), 1.0)
        own = smooth(world.ranges, 48.0)
        inside = noise.smoothstep((own - FOOT[0]) / (FOOT[1] - FOOT[0]))
        lifted = world.height + (np.minimum(spread, SPREAD * own) - world.ranges) * inside
        return smooth(np.where(world.land, lifted, world.height), MASSIF), inside

    def continent(self):
        """The whole continent at CONTINENT metres a pixel."""
        coarse, finer = grids.over_world(self.size, COARSE), grids.over_world(self.size, CONTINENT)
        height = self._erode(self._coarse.at(coarse) + self._fine_noise(coarse, 128.0), coarse)
        return self._erode(grids.Layer(coarse, height).at(finer) + self._fine_noise(finer, 64.0), finer)

    def use_continent(self, height):
        """Takes what continent() gave, now or in an earlier run, for the tiles."""
        grid = grids.over_world(self.size, CONTINENT)
        self._continent = grids.Layer(grid, height)
        self._continent.at(grids.Grid(0.0, 0.0, 1.0, 1))  # so that the worker processes share its spline
        ends = height <= self.sea_level
        beds = self.waters.banks(grid).beds
        down, drained = runoff.run_water(runoff.flood(np.where(beds & ~ends, height - np.float32(TRENCH), height), ends), ends)
        from_ = np.nonzero(down >= 0)[0]
        self._streams = from_, down[from_], drained[from_] * CONTINENT ** 2

    def tile(self, grid):
        """[grid], at PIXEL metres a pixel, in full detail."""
        before = self._continent
        for pixel in TILE_STAGES:
            times = round(pixel / PIXEL)
            finer = grids.Grid(grid.x0, grid.z0, pixel, (grid.count - 1) // times + 1).grown(MARGIN)
            start = before.at(finer) + self._fine_noise(finer, 8 * pixel)
            if self.waters.land(finer).any():
                start = self._erode(start, finer, self._inflow(finer))
            before = grids.Layer(finer, start)
        room = round(MARGIN / PIXEL)
        return start[room:-room, room:-room]

    def _fine_noise(self, grid, longest):
        """Fractal noise in metres, from wavelength [longest] down to two pixels.
        It is rougher where the coarse ground is steep, still more in the ranges, and half as strong at
        half the wavelength, which goes on from the noise in the coarse map."""
        x, z = _turned(*grid.places())
        rough = self._rough.at(grid, 1) * (1.0 + (CRAGS - 1.0) * self._ranges.at(grid, 1))
        total, wavelength = np.zeros_like(x), longest
        while wavelength >= 2 * grid.pixel:
            # A channel for each wavelength, so that every resolution has the same hills.
            total += wavelength * noise.fractal(x, z, self.seed, f"fine_{wavelength:g}", wavelength, 1)
            wavelength /= 2
        return (total * rough).astype(np.float32)

    def _inflow(self, grid):
        """The m2 that drain into [grid] at each of its pixels, by the
        continent: at each place where water crosses into it."""
        from_, to, drained = self._streams
        whole = self._continent.grid

        def place(cells):
            x, z = whole.x0 + cells % whole.count * whole.pixel, whole.z0 + cells // whole.count * whole.pixel
            return np.rint((z - grid.z0) / grid.pixel).astype(int), np.rint((x - grid.x0) / grid.pixel).astype(int)

        def inside(at):
            return (at[0] > 2) & (at[1] > 2) & (at[0] < grid.count - 3) & (at[1] < grid.count - 3)

        at = place(to)
        crossing = ~inside(place(from_)) & inside(at)
        inflow = np.zeros(grid.shape)
        np.add.at(inflow, (at[0][crossing], at[1][crossing]), drained[crossing])
        return inflow

    def fill_hollows(self, surface, ends, grid):
        """[surface] with its hollows filled: all the way on the plains, and up
        to HOLLOW metres in the ranges. [ends] is where water ends."""
        limit = HOLLOW / np.maximum(self._ranges.at(grid, 1), 1e-3)
        return np.minimum(runoff.fill(surface, ends, np.float32(FAN * grid.pixel)), surface + limit)

    def _erode(self, height, grid, inflow=None):
        """One stage: [height] on [grid], eroded. [inflow] is how many m2 drain
        into each pixel from outside the grid."""
        steps, erosion = STAGES[grid.pixel]
        land = self.waters.land(grid)
        surface, height = height.astype(np.float64), height.copy()
        lowest = np.full(grid.shape, self.sea_level + waters.COAST_STEP)  # what nothing wears down below
        lake, shore = np.zeros(grid.shape, bool), np.zeros(grid.shape, bool)
        levels = np.zeros(grid.shape)
        for level, inside in self.waters.lakes_at(grid):
            here = inside > 0
            lake |= here
            levels[here] = level
            height[here] = np.minimum(height[here], level - waters.LAKE_EDGE)
            near = ~here & land & (inside > -waters.SHORE_REACH)
            surface[near] = np.maximum(surface[near], waters.shore_height(level, inside[near]))
            at_shore = near & (inside >= -waters.SHORE)
            lowest[at_shore] = level + waters.RISE
            shore |= at_shore
        banks = self.waters.banks(grid)
        most, beds, slow = banks.most, banks.beds, banks.slow
        # The ground beside a river wears down no lower than its bed, or streams
        # would dig a deeper valley next to it. Its banks are raised at the end
        # (Waters.shape()): here they would keep those streams out of the river.
        beside = np.maximum(np.minimum(banks.base, surface), banks.low)
        lowest = np.where(beds, most, np.minimum(np.maximum(lowest, beside), most)).astype(np.float32)
        surface = np.maximum(np.minimum(surface, most), lowest).astype(np.float32)
        surface[~land] = self.sea_level
        surface[lake] = levels[lake]
        # A lake is an end, like the sea: what flows out of it is a river of its own.
        ends = ~land | lake
        if grid.pixel == COARSE:
            surface = np.where(ends, surface, np.minimum(self.fill_hollows(surface, ends, grid), np.maximum(most, lowest))).astype(np.float32)
        surface = runoff.flood(surface, ends)

        model = RasterModelGrid(grid.shape, xy_spacing=grid.pixel)
        ground = model.add_field("topographic__elevation", surface.astype(np.float64).ravel(), at="node")
        model.status_at_node[ends.ravel()] = model.BC_NODE_IS_FIXED_VALUE
        water_in = np.ones(ground.size)
        if inflow is not None:
            water_in += inflow.ravel() / grid.pixel ** 2
        model.add_field("water__unit_flux_in", water_in, at="node")
        x, z = grid.places()
        ranges = self._ranges.at(grid, 1)
        rock = np.clip(0.5 + 1.1 * noise.fractal(x, z, self.seed, "hardness", 320.0, 5), 0.0, 1.0)
        # Hard rock wears more slowly, which also keeps the streams off straight lines.
        # A river has more water than falls on the ground round it, so it wears more.
        # Where it falls fast it does so, because the ground beside it wears down too.
        held = (lake | slow | shore).ravel()
        wear = np.where(held, 0.0, np.where(beds.ravel(), 3.0, 1.6 - 1.2 * rock.ravel()))
        # The water runs over a slightly uneven copy of the ground, or it would keep to
        # the grid's eight directions: uneven in the same way every step, so that
        # it deepens its gullies and doesn't move over the slope. A river keeps to
        # its bed: beside it, it would dig another.
        way = model.add_zeros("way_of_the_water", at="node")
        bend = noise.fractal(*_turned(x, z), self.seed, f"way_{grid.pixel:g}", 3.0 * grid.pixel, 1)
        water = FlowAccumulator(model, surface="way_of_the_water", flow_director="FlowDirectorD8")
        streams = FastscapeEroder(model, K_sp=wear, m_sp=0.5, n_sp=1.0, discharge_field="surface_water__discharge")
        soil = self._soil.at(grid, 1).ravel()
        creep = LinearDiffuser(model, linear_diffusivity=np.maximum(CREEP[grid.pixel] / steps * soil * (wear > 0), 1e-6), method="simple")
        torrents = FastscapeEroder(model, K_sp=np.where(held | beds.ravel(), 0.0, ranges.ravel() * wear), m_sp=TORRENT, n_sp=1.0,
                                   discharge_field="surface_water__discharge")
        # A tile is not lifted: how much would depend on where its edges are.
        lift_to = self._lift_to.at(grid) if inflow is None else None
        tilt = 0.22 * x + 0.13 * z + 60.0 * noise.fractal(x, z, self.seed, "tilt", 420.0, 4)
        knots = self._peaks.at(grid, 1) + KNOTS[1] * ranges * noise.fractal(*_turned(x, z), self.seed, "knots", KNOTS[0], 4)
        for step in range(steps):
            now = ground.reshape(grid.shape)
            if lift_to is not None:
                lift = ranges * np.maximum(lift_to - ndimage.gaussian_filter(now, MASSIF / grid.pixel), 0.0)
                now[:] = np.where(ends, now, np.minimum(now + lift, np.maximum(most, lowest)))
            uneven = UNEVEN * grid.pixel * np.hypot(*np.gradient(now, grid.pixel)) * bend
            uneven = np.where(beds, -TRENCH, np.maximum(uneven, lowest - now))
            way[:] = runoff.flood(np.where(ends, now, now + uneven).astype(np.float32), ends).ravel()
            water.run_one_step()
            streams.run_one_step(erosion / steps)
            torrents.run_one_step(TORRENTS[grid.pixel] / steps)
            creep.run_one_step(1.0)
            hard = rock + knots
            if grid.pixel < COARSE:  # whose pixels are too wide for beds
                hard += BEDS[1] * ranges * noise.fractal(ground.reshape(grid.shape) + tilt, np.full(grid.shape, 0.5), self.seed, "beds", BEDS[0], 2)
            hard = np.clip(hard, 0.0, 1.0)
            steepest = (SHORT[grid.pixel] * (STEEPEST[0] + (STEEPEST[1] - STEEPEST[0]) * hard ** 1.5)).astype(np.float32)
            slid = runoff.limit_slope(ground.reshape(grid.shape).astype(np.float32), grid.pixel, steepest).ravel()
            slide = SLIDE[grid.pixel] * (ground - slid)
            if lift_to is None:
                slide -= ndimage.gaussian_filter(slide.reshape(grid.shape) * ranges, REST / grid.pixel).ravel() * ranges.ravel()
            ground[~held] -= slide[~held]
            ground[:] = np.where(ends.ravel(), ground, np.maximum(ground, lowest.ravel()))
            # Creep can close a stream: open it again.
            ground[:] = runoff.flood(ground.reshape(grid.shape).astype(np.float32), ends).ravel()
        result = np.maximum(ground.reshape(grid.shape), lowest).astype(np.float32)
        # Under a lake and the sea the ground is what the coarse map says.
        return np.where(lake | ~land, height, result)
