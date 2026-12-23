"""Way B: stream-power erosion with Landlab, on the coarse ground plus fine
noise (detail.py, #246).

It goes from coarse to fine. The whole continent is eroded at 16 m and then at
8 m a pixel, which settles where the valleys are. A crop is cut out of that
with a margin round it, and eroded again at 4 m and 2 m; the water that enters
the crop from outside comes in where it does on the 8 m map. The last step, to
1 m, is only noise.

The rivers of the coarse map are given: their beds are cut first, down to the
water levels the map has for them, and only where a river falls fast is its
bed eroded further. The lakes and their shores stay as they are.
"""

import numpy as np
from landlab import RasterModelGrid
from landlab.components import FastscapeEroder, FlowAccumulator, LinearDiffuser
from scipy import ndimage

import ground
from ground import COARSE, RIVER_DEPTH, RIVER_HALF_WIDTH, WHOLE_PIXEL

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
BANK = 0.5  # tangent of a river's banks
SHORE = 24.0  # metres round a lake that nothing wears down
MARGIN = 256.0  # metres round a crop that are eroded with it and thrown away


def cut_rivers(world, height, area):
    """(the ground with the rivers' beds cut in it; how high those are, minus
    infinity elsewhere; and where they must stay as they are: not where a
    river falls fast, because the ground round it wears down there, and would
    leave the bed standing out)."""
    half = max(RIVER_HALF_WIDTH, 0.75 * area.pixel)
    distance, level = ground.river_field(world, area, 120.0)
    _, fall = ground.river_field(world, area, half, falls=True)
    bank = level - RIVER_DEPTH + BANK * np.maximum(distance - half, 0.0)
    near = np.isfinite(distance)
    cut = np.where(near, np.minimum(height, bank), height).astype(np.float32)
    return cut, np.where(distance <= half, level - RIVER_DEPTH, -np.inf), (distance <= half) & (fall < 0.02)


def erode(world, height, area, inflow=None):
    """One stage: [height] on [area], eroded. [inflow] is how many m2 drain
    into each pixel from outside the area."""
    steps, erosion = STAGES[area.pixel]
    whole = ground.whole(COARSE)
    land = ground.sample(world.land, whole, area, 1) > 0.5
    lake = np.zeros_like(land)
    surface, height = height.copy(), height.copy()
    lowest = np.full_like(height, world.sea_level + 0.05)  # what the shores of the lakes may not go below
    by_lake, inside_of = np.zeros_like(land), {}
    for number, level in world.lake_levels.items():
        inside = (ground.sample(world.water == number, whole, area, 1) > 0.5) & land
        inside_of[number] = inside
        lake |= inside
        surface[inside] = level
        height[inside] = np.minimum(height[inside], level - 0.4)
        if inside.any():
            away = ndimage.distance_transform_edt(~inside) * area.pixel
            near = ~inside & land & (away <= 300.0)
            # A low bank all round, which falls off to the ground behind it.
            surface[near] = np.maximum(surface, level + 0.3 - 0.03 * np.maximum(away - SHORE, 0.0))[near]
            lowest[near & (away <= SHORE)] = level + 0.3
            by_lake |= near
    shore = lowest > world.sea_level + 0.05
    surface, beds, bed = cut_rivers(world, surface, area)
    river = np.isfinite(beds)
    lowest = np.where(river, np.where(by_lake, beds, world.sea_level + 0.05), lowest).astype(np.float32)
    surface = np.where(land & ~lake, np.maximum(surface, lowest), surface).astype(np.float32)
    surface[~land] = world.sea_level
    for number, level in world.lake_levels.items():
        surface[inside_of[number]] = level
    # A lake is an end, like the sea: what flows out of it is a river of its own.
    ends = ~land | lake
    surface, _ = ground.flood(surface, ends, True)

    grid = RasterModelGrid(height.shape, xy_spacing=area.pixel)
    z = grid.add_field("topographic__elevation", surface.astype(np.float64).ravel(), at="node")
    grid.status_at_node[ends.ravel()] = grid.BC_NODE_IS_FIXED_VALUE
    flux = np.ones(z.size)
    if inflow is not None:
        flux += inflow.ravel() / area.pixel ** 2
    grid.add_field("water__unit_flux_in", flux, at="node")
    x, zz = area.grid()
    rock = np.clip(0.5 + 1.1 * ground.noise.fractal(x, zz, world.seed, "hardness", 320.0, 5), 0.0, 1.0)
    # Hard rock wears more slowly, which also keeps the streams off straight lines.
    # A river has more water than falls on the ground round it, so it wears more.
    held = (lake | bed | shore).ravel()
    wear = np.where(held, 0.0, np.where(river.ravel(), 3.0, 1.6 - 1.2 * rock.ravel()))
    # The water runs over a slightly uneven copy of the ground, uneven in another
    # way every step. Otherwise it keeps to the grid's eight directions.
    way = grid.add_zeros("way_of_the_water", at="node")
    water = FlowAccumulator(grid, surface="way_of_the_water", flow_director="FlowDirectorD8")
    streams = FastscapeEroder(grid, K_sp=wear, m_sp=0.5, n_sp=1.0, discharge_field="surface_water__discharge")
    soil = ground.sample(np.where(world.height < world.layout["rock_above"], 1.0, 0.4), whole, area, 1).ravel()
    creep = LinearDiffuser(grid, linear_diffusivity=np.maximum(CREEP[area.pixel] / steps * soil * (wear > 0), 1e-6), method="simple")
    steepest = (STEEPEST[0] + (STEEPEST[1] - STEEPEST[0]) * rock).astype(np.float32)
    for step in range(steps):
        now = z.reshape(height.shape)
        uneven = UNEVEN * area.pixel * np.hypot(*np.gradient(now, area.pixel)) \
            * ground.noise.fractal(x, zz, world.seed, f"way_{area.pixel:g}_{step}", 3.0 * area.pixel, 1)
        way[:] = ground.flood(np.where(ends, now, np.maximum(now + uneven, lowest)).astype(np.float32), ends, True)[0].ravel()
        water.run_one_step()
        streams.run_one_step(erosion / steps)
        creep.run_one_step(1.0)
        slid = ground.limit_slope(z.reshape(height.shape), area.pixel, steepest).ravel()
        # Blurred, because the slide itself runs in eight straight directions.
        moved = ndimage.gaussian_filter((z - slid).reshape(height.shape), 1.5).ravel()
        z[~held] -= SLIDE * moved[~held]
        z[:] = np.where(ends.ravel(), z, np.maximum(z, lowest.ravel()))
        # Creep can close a stream: open it again.
        z[:] = ground.flood(z.reshape(height.shape).astype(np.float32), ends, True)[0].ravel()
    result = np.maximum(z.reshape(height.shape), lowest).astype(np.float32)
    # Under a lake and the sea the ground is what the coarse map says.
    return np.where(lake | ~land, height, result)


def whole_world(world):
    """The whole continent at 8 m a pixel."""
    area = ground.whole(COARSE)
    height = erode(world, world.height.astype(np.float32) + ground.fine_noise(world, area, 128.0), area)
    finer = ground.whole(WHOLE_PIXEL)
    return erode(world, ground.sample(height, area, finer) + ground.fine_noise(world, finer, 64.0), finer)


def inflow_of(world, height, area):
    """The m2 that drain into [area] at each of its pixels, by the whole map
    [height] at 8 m: at each place where water crosses into it."""
    source = ground.whole(WHOLE_PIXEL)
    ends = height <= world.sea_level
    surface, _ = ground.flood(height, ends, False)
    down, drained = ground.run_water(surface, ends)
    n = source.count
    cells = np.nonzero(down >= 0)[0]

    def place(cell):
        x, z = source.x0 + (cell % n + 0.5) * WHOLE_PIXEL, source.z0 + (cell // n + 0.5) * WHOLE_PIXEL
        return np.floor((z - area.z0) / area.pixel).astype(int), np.floor((x - area.x0) / area.pixel).astype(int)

    def inside(at):
        return (at[0] > 2) & (at[1] > 2) & (at[0] < area.count - 3) & (at[1] < area.count - 3)

    to = place(down[cells])
    crossing = ~inside(place(cells)) & inside(to)
    inflow = np.zeros((area.count, area.count))
    np.add.at(inflow, (to[0][crossing], to[1][crossing]), drained[cells[crossing]] * WHOLE_PIXEL ** 2)
    return inflow


def part(world, height, area):
    """[area] (at 1 m a pixel) in full detail, out of the whole map [height]."""
    source, before = ground.whole(WHOLE_PIXEL), height
    for pixel in (4.0, 2.0):
        finer = area.at(pixel).grown(MARGIN)
        start = ground.sample(before, source, finer) + ground.fine_noise(world, finer, 8 * pixel)
        before, source = erode(world, start, finer, inflow_of(world, height, finer)), finer
    result = ground.sample(before, source, area) + 0.5 * ground.fine_noise(world, area, 4.0)
    return cut_rivers(world, result, area)[0]
