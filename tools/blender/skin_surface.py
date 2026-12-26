"""The base body's skin as a surface, for tools/blender/build_skin.py: where in space each pixel of its
textures lies, so that relief and colour can be made in space, and not on the texture. What is made so
has no seams: both sides of a seam are the same place.

Only numpy: it reads base_body.glb itself. Space is the .glb's: metres, y up, z to the front, and x to the
character's left, of the neutral body in its rest pose.
"""

import numpy

import glb_quantize


class Body:
    """The Body of [path], the base body's .glb. Vertices that differ only in their place in the
    texture are one here; corners[] are the triangles' vertices, uv[] their places in the texture."""

    def __init__(self, path):
        gltf, binary = glb_quantize.read_glb(path)
        mesh = next(mesh for mesh in gltf["meshes"] if mesh["name"] == "Body")
        part = mesh["primitives"][0]

        def values(index):
            return numpy.array(glb_quantize.accessor_values(gltf, binary, index), dtype=numpy.float64)

        first = self.take(values(part["attributes"]["POSITION"]), values(part["attributes"]["NORMAL"]),
                          values(part["attributes"]["TEXCOORD_0"]), values(part["indices"]).astype(int).reshape(-1, 3))
        self.shade = values(part["attributes"]["COLOR_0"])[first]
        targets = dict(zip(mesh["extras"]["targetNames"], part["targets"]))
        self._shape = lambda name: values(targets[name]["POSITION"])[first]
        skin = next(skin for skin in gltf["skins"] if skin.get("name") != "Eyes")
        binds = values(skin["inverseBindMatrices"]).reshape(-1, 4, 4)
        self.joints = {gltf["nodes"][joint]["name"]: numpy.linalg.inv(bind.T)[:3, 3]
                       for joint, bind in zip(skin["joints"], binds)}

    def take(self, points, normals, places, corners):
        """The mesh: its vertices, each once for each of its [places] in the texture, and its triangles.
        Returns the first copy of each vertex."""
        _, first, self.one = numpy.unique(numpy.round(points, 5), axis=0, return_index=True, return_inverse=True)
        self.one = self.one.ravel()
        self.points = points[first]
        self.normals = normals[first]
        self.corners = self.one[corners]
        self.copies = corners
        self.places = places
        self.uv = places[corners]
        self.edges = _edges(self.corners)
        return first

    def moves(self, **shapes):
        """How far these blend shapes, with weights, move each vertex."""
        return sum(self._shape(name) * weight for name, weight in shapes.items())

    def spread(self, values, steps):
        """[values], one row for each vertex, smoothed over the surface: each step takes a vertex half way
        to the mean of its neighbours."""
        a, b = self.edges.T
        count = numpy.bincount(numpy.concatenate([a, b]), minlength=len(self.points)).astype(float)
        out = numpy.array(values, dtype=float)
        flat = out.reshape(len(out), -1)
        for _ in range(steps):
            total = numpy.stack([numpy.bincount(a, column[b], len(count)) + numpy.bincount(b, column[a], len(count))
                                 for column in flat.T], axis=1)
            flat = 0.5 * flat + 0.5 * total / count[:, None]
        return flat.reshape(out.shape)

    def normals_of(self, points):
        """The normals of the vertices when they are at [points]."""
        a, b, c = (points[self.corners[:, i]] for i in range(3))
        faces = numpy.cross(b - a, c - a)
        out = numpy.zeros_like(points)
        for i in range(3):
            numpy.add.at(out, self.corners[:, i], faces)
        return out / numpy.maximum(numpy.linalg.norm(out, axis=1), 1e-12)[:, None]


def _edges(corners):
    """The edges of these triangles, each once."""
    ends = numpy.concatenate([corners[:, [0, 1]], corners[:, [1, 2]], corners[:, [2, 0]]])
    return numpy.unique(numpy.sort(ends, axis=1), axis=0)


class Pixels:
    """What part of [body] each pixel of a square texture of [size] shows, rows from the top. Up to [margin]
    pixels outside its islands a pixel shows where the nearest triangle, made larger, would be, so that a
    slope can be taken at an island's edge as well."""

    def __init__(self, body, size, margin=8):
        self.body = body
        self.size = size
        shown = numpy.full((size, size), -1, dtype=numpy.int32)
        uv = body.uv * size
        low = numpy.clip(numpy.floor(uv.min(axis=1) - 0.5).astype(int), 0, size - 1)
        high = numpy.clip(numpy.ceil(uv.max(axis=1) - 0.5).astype(int), 0, size - 1)
        for index, corners in enumerate(uv):
            y, x = numpy.mgrid[low[index, 1]:high[index, 1] + 1, low[index, 0]:high[index, 0] + 1]
            shares = _shares(corners, numpy.stack([x, y], axis=-1) + 0.5)
            if shares is not None:
                there = shown[low[index, 1]:high[index, 1] + 1, low[index, 0]:high[index, 0] + 1]
                there[(shares >= -1e-6).all(axis=-1)] = index
        # The islands, without the margin.
        self.inside = shown >= 0
        for _ in range(margin):
            empty = shown < 0
            for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
                near = numpy.roll(shown, step, axis=axis)
                take = empty & (shown < 0) & (near >= 0)
                shown[take] = near[take]
        self.rows, self.columns = numpy.nonzero(shown >= 0)
        self.triangles = shown[self.rows, self.columns]
        self.shares = _shares(uv[self.triangles], numpy.stack([self.columns, self.rows], axis=-1) + 0.5)
        self.corners = body.corners[self.triangles]
        self.points = self.of(body.points)
        normals = self.of(body.normals, clamped=True)
        self.normals = normals / numpy.linalg.norm(normals, axis=1, keepdims=True)

    def of(self, values, clamped=False):
        """[values] of the vertices, at each pixel."""
        shares = self.shares
        if clamped:
            shares = numpy.clip(shares, 0.0, 1.0)
            shares = shares / shares.sum(axis=1, keepdims=True)
        picked = values[self.corners]
        return numpy.einsum("ij,ij...->i...", shares, picked)

    def matched(self, picture, sigma, steps=14, keeps=0.86):
        """[picture] (of numbers above 0) with both sides of every seam alike: what sets them apart, over [sigma]
        pixels, is shared between the two, and fades out over the surface away from the seam."""
        body = self.body
        there = self.inside.astype(numpy.float64)
        near = lambda values: self._gauss(values, sigma)
        weight = near(there)
        soft = near(numpy.log(numpy.maximum(picture, 1e-4)) * there[..., None]) / numpy.maximum(weight, 1e-6)[..., None]
        columns = numpy.clip((body.places[:, 0] * self.size).astype(int), 0, self.size - 1)
        rows = numpy.clip((body.places[:, 1] * self.size).astype(int), 0, self.size - 1)
        own = soft[rows, columns]
        count = numpy.bincount(body.one)
        mean = numpy.stack([numpy.bincount(body.one, part) for part in own.T], axis=1) / count[:, None]
        seam = count[body.one] > 1
        apart = numpy.where(seam[:, None], mean[body.one] - own, 0.0)
        a, b = _edges(body.copies).T
        around = numpy.bincount(numpy.concatenate([a, b]), minlength=len(own)).astype(float)
        spread = apart.copy()
        for _ in range(steps):
            total = numpy.stack([numpy.bincount(a, part[b], len(own)) + numpy.bincount(b, part[a], len(own))
                                 for part in spread.T], axis=1)
            spread = numpy.where(seam[:, None], apart, keeps * total / numpy.maximum(around, 1.0)[:, None])
        shares = numpy.clip(self.shares, 0.0, 1.0)
        shares /= shares.sum(axis=1, keepdims=True)
        change = numpy.einsum("ij,ijk->ik", shares, spread[body.copies[self.triangles]])
        out = picture.copy()
        out[self.rows, self.columns] *= numpy.exp(change)
        return out

    @staticmethod
    def _gauss(values, sigma):
        reach = int(numpy.ceil(2.5 * sigma))
        weights = numpy.exp(-0.5 * (numpy.arange(-reach, reach + 1) / sigma) ** 2)
        for axis in (0, 1):
            values = sum(weight * numpy.roll(values, step, axis=axis)
                         for step, weight in zip(range(-reach, reach + 1), weights / weights.sum()))
        return values

    def smooth(self, values):
        """One number for each vertex, at each pixel, without the triangles' facets: each corner says how it goes
        on from there, by its slope, and the nearest one counts most."""
        body = self.body
        a, b = body.edges.T
        normal = body.normals
        # The slope at each vertex, by least squares over its edges, in the plane of the surface.
        system = numpy.einsum("ni,nj->nij", normal, normal) * 1e-4
        right = numpy.zeros((len(normal), 3))
        for i, j in ((a, b), (b, a)):
            way = body.points[j] - body.points[i]
            weight = 1.0 / numpy.maximum((way * way).sum(axis=1), 1e-10)
            numpy.add.at(system, i, numpy.einsum("ni,nj->nij", way, way) * weight[:, None, None])
            numpy.add.at(right, i, way * ((values[j] - values[i]) * weight)[:, None])
        system += numpy.eye(3) * 1e-6
        slope = numpy.linalg.solve(system, right[..., None])[..., 0]
        weight = numpy.clip(self.shares, 0.0, 1.0) ** 2
        weight /= weight.sum(axis=1, keepdims=True)
        way = self.points[:, None] - body.points[self.corners]
        return (weight * (values[self.corners] + (slope[self.corners] * way).sum(axis=-1))).sum(axis=1)

    def image(self, values, empty=0.0):
        """[values] of the pixels as a picture."""
        values = numpy.asarray(values)
        out = numpy.full((self.size, self.size) + values.shape[1:], empty, dtype=numpy.float64)
        out[self.rows, self.columns] = values
        return out

    def blurred(self, values, sigma):
        """[values] of the pixels, blurred in the texture. As the margin shows what is beyond an island's edge,
        both sides of a seam stay alike for a [sigma] of up to a third of it."""
        there = self._gauss(self.image(numpy.ones(len(self.rows))), sigma)
        picture = self._gauss(self.image(values), sigma)
        return (picture / numpy.maximum(there, 1e-9))[self.rows, self.columns]

    def slopes(self, height):
        """The tangent-space normals (x to the right, y up in the texture, z out) of relief [height],
        metres for each pixel, as (x / z, y / z)."""
        across, down = self._steps(height)
        point_across, point_down = (numpy.stack(parts, axis=-1) for parts in
                                    zip(*(self._steps(self.points[:, i]) for i in range(3))))
        normal = self.normals
        point_across -= normal * (normal * point_across).sum(axis=1, keepdims=True)
        point_down -= normal * (normal * point_down).sum(axis=1, keepdims=True)
        aa, dd = (point_across ** 2).sum(axis=1), (point_down ** 2).sum(axis=1)
        ad = (point_across * point_down).sum(axis=1)
        size = numpy.maximum(aa * dd - ad * ad, 1e-16)
        slope = (point_across * ((dd * across - ad * down) / size)[:, None]
                 + point_down * ((aa * down - ad * across) / size)[:, None])
        tangent = point_across / numpy.maximum(numpy.linalg.norm(point_across, axis=1, keepdims=True), 1e-9)
        up = numpy.cross(normal, tangent)
        up *= numpy.where((up * point_down).sum(axis=1) > 0.0, -1.0, 1.0)[:, None]
        return numpy.stack([-(slope * tangent).sum(axis=1), -(slope * up).sum(axis=1)], axis=-1)

    def _steps(self, values):
        """How much [values] changes from a pixel to the next, across and down."""
        picture = self.image(values, numpy.nan)
        steps = []
        for axis in (1, 0):
            after = numpy.roll(picture, -1, axis=axis) - picture
            before = picture - numpy.roll(picture, 1, axis=axis)
            step = numpy.where(numpy.isnan(after), before, numpy.where(numpy.isnan(before), after, (after + before) / 2.0))
            steps.append(numpy.nan_to_num(step)[self.rows, self.columns])
        return steps


def _shares(corners, at):
    """How much of each corner is in the places [at], or None for a triangle without any size. [corners] is one
    triangle, or one for each place."""
    a, b, c = (corners[..., i, :] for i in range(3))
    area = (b[..., 0] - a[..., 0]) * (c[..., 1] - a[..., 1]) - (b[..., 1] - a[..., 1]) * (c[..., 0] - a[..., 0])
    if corners.ndim == 2 and abs(area) < 1e-9:
        return None
    area = numpy.where(numpy.abs(area) < 1e-9, 1e-9, area)
    x, y = at[..., 0], at[..., 1]
    first = ((b[..., 0] - x) * (c[..., 1] - y) - (b[..., 1] - y) * (c[..., 0] - x)) / area
    second = ((c[..., 0] - x) * (a[..., 1] - y) - (c[..., 1] - y) * (a[..., 0] - x)) / area
    return numpy.stack([first, second, 1.0 - first - second], axis=-1)
