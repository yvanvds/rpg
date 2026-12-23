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
STAGES = {16.0: (20, 0.16), 8.0: (12, 0.06), 4.0: (10, 0.04), 2.0: (8, 0.025)}
# How much soil creeps down the slopes, in m2 over all steps of a stage: it
# rounds the crests over about its square root. Bare rock creeps far less.
CREEP = {16.0: 400.0, 8.0: 120.0, 4.0: 30.0, 2.0: 6.0}
# Tangents: slopes slide until they are about this steep, which differs from
# place to place (hard and soft rock), so that some stay cliffs.
STEEPEST = (0.6, 1.5)
SLIDE = 0.3  # how much of that slide happens in one step
UNEVEN = 1.5  # how uneven the ground is for the water, against its fall over one pixel
TRENCH = 3.0  # metres: how much lower a river's bed counts for the water, so that it stays in it
MARGIN = 256.0  # metres round a tile that are eroded with it and thrown away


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
        self._continent = None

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
        beds = self.waters.banks(grid)[3]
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
        It is rougher where the coarse ground is steep, and half as strong at
        half the wavelength, which goes on from the noise in the coarse map."""
        x, z = grid.places()
        total, wavelength = np.zeros_like(x), longest
        while wavelength >= 2 * grid.pixel:
            # A channel for each wavelength, so that every resolution has the same hills.
            total += wavelength * noise.fractal(x, z, self.seed, f"fine_{wavelength:g}", wavelength, 1)
            wavelength /= 2
        return (total * self._rough.at(grid, 1)).astype(np.float32)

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
        most, least, base, beds, slow = self.waters.banks(grid)
        # The ground beside a river wears down no lower than its bed, or streams
        # would dig a deeper valley next to it. Its banks are raised at the end
        # (Waters.shape()): here they would keep those streams out of the river.
        beside = np.maximum(np.minimum(base, surface), least - waters.RIVER_DEPTH - waters.RISE)
        lowest = np.where(beds, most, np.minimum(np.maximum(lowest, beside), most)).astype(np.float32)
        surface = np.maximum(np.minimum(surface, most), lowest).astype(np.float32)
        surface[~land] = self.sea_level
        surface[lake] = levels[lake]
        # A lake is an end, like the sea: what flows out of it is a river of its own.
        ends = ~land | lake
        surface = runoff.flood(surface, ends)

        model = RasterModelGrid(grid.shape, xy_spacing=grid.pixel)
        ground = model.add_field("topographic__elevation", surface.astype(np.float64).ravel(), at="node")
        model.status_at_node[ends.ravel()] = model.BC_NODE_IS_FIXED_VALUE
        water_in = np.ones(ground.size)
        if inflow is not None:
            water_in += inflow.ravel() / grid.pixel ** 2
        model.add_field("water__unit_flux_in", water_in, at="node")
        x, z = grid.places()
        rock = np.clip(0.5 + 1.1 * noise.fractal(x, z, self.seed, "hardness", 320.0, 5), 0.0, 1.0)
        # Hard rock wears more slowly, which also keeps the streams off straight lines.
        # A river has more water than falls on the ground round it, so it wears more.
        # Where it falls fast it does so, because the ground beside it wears down too.
        held = (lake | slow | shore).ravel()
        wear = np.where(held, 0.0, np.where(beds.ravel(), 3.0, 1.6 - 1.2 * rock.ravel()))
        # The water runs over a slightly uneven copy of the ground, uneven in another
        # way every step. Otherwise it keeps to the grid's eight directions. A river
        # keeps to its bed: beside it, it would dig another.
        way = model.add_zeros("way_of_the_water", at="node")
        water = FlowAccumulator(model, surface="way_of_the_water", flow_director="FlowDirectorD8")
        streams = FastscapeEroder(model, K_sp=wear, m_sp=0.5, n_sp=1.0, discharge_field="surface_water__discharge")
        soil = self._soil.at(grid, 1).ravel()
        creep = LinearDiffuser(model, linear_diffusivity=np.maximum(CREEP[grid.pixel] / steps * soil * (wear > 0), 1e-6), method="simple")
        steepest = (STEEPEST[0] + (STEEPEST[1] - STEEPEST[0]) * rock).astype(np.float32)
        for step in range(steps):
            now = ground.reshape(grid.shape)
            uneven = UNEVEN * grid.pixel * np.hypot(*np.gradient(now, grid.pixel)) \
                * noise.fractal(x, z, self.seed, f"way_{grid.pixel:g}_{step}", 3.0 * grid.pixel, 1)
            uneven = np.where(beds, -TRENCH, np.maximum(uneven, lowest - now))
            way[:] = runoff.flood(np.where(ends, now, now + uneven).astype(np.float32), ends).ravel()
            water.run_one_step()
            streams.run_one_step(erosion / steps)
            creep.run_one_step(1.0)
            slid = runoff.limit_slope(ground.reshape(grid.shape), grid.pixel, steepest).ravel()
            # Blurred, because the slide itself runs in eight straight directions.
            moved = ndimage.gaussian_filter((ground - slid).reshape(grid.shape), 1.5).ravel()
            ground[~held] -= SLIDE * moved[~held]
            ground[:] = np.where(ends.ravel(), ground, np.maximum(ground, lowest.ravel()))
            # Creep can close a stream: open it again.
            ground[:] = runoff.flood(ground.reshape(grid.shape).astype(np.float32), ends).ravel()
        result = np.maximum(ground.reshape(grid.shape), lowest).astype(np.float32)
        # Under a lake and the sea the ground is what the coarse map says.
        return np.where(lake | ~land, height, result)
