"""Gradient noise for the world tool (build_world.py).

Every value is a function of a position in metres, the world's seed and the
name of a channel, and of nothing else: not of the map's resolution, and not
of the order in which anything is computed. So a change to one feature of the
layout never reshuffles the noise somewhere else. Only additions,
multiplications and integer hashes are used, no library function whose last
bit may differ between machines.

With numba, which the environment of the detailed ground has, a compiled loop
does the same operations in the same order, so that the values are the same to
the last bit, in about a tenth of the time (#483).
"""

import zlib

import numpy as np

try:
    from numba import njit
except ImportError:
    # The coarse map does without.
    njit = None

# Sixteen unit vectors, evenly round the circle.
_A, _B, _C = 0.9238795325112867, 0.7071067811865476, 0.3826834323650898
_DIRECTIONS = np.array([
    (1, 0), (_A, _C), (_B, _B), (_C, _A), (0, 1), (-_C, _A), (-_B, _B), (-_A, _C),
    (-1, 0), (-_A, -_C), (-_B, -_B), (-_C, -_A), (0, -1), (_C, -_A), (_B, -_B), (_A, -_C),
])


def smoothstep(t):
    """0 below 0, 1 above 1, and smooth between."""
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _hash(ix, iz, seed):
    h = ix * np.uint32(0x27D4EB2D) ^ iz * np.uint32(0x165667B1) ^ np.uint32(seed)
    h = (h ^ (h >> np.uint32(15))) * np.uint32(0x85EBCA6B)
    h = (h ^ (h >> np.uint32(13))) * np.uint32(0xC2B2AE35)
    return h ^ (h >> np.uint32(16))


def gradient(x, z, wavelength, seed):
    """One octave of gradient noise, from -1 to 1 and 0 on average."""
    x, z = x / wavelength, z / wavelength
    fx, fz = np.floor(x), np.floor(z)
    ix, iz = fx.astype(np.int64).astype(np.uint32), fz.astype(np.int64).astype(np.uint32)
    x, z = x - fx, z - fz
    u = x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
    v = z * z * z * (z * (z * 6.0 - 15.0) + 10.0)

    def corner(dx, dz):
        direction = _DIRECTIONS[_hash(ix + np.uint32(dx), iz + np.uint32(dz), seed) & np.uint32(15)]
        return direction[..., 0] * (x - dx) + direction[..., 1] * (z - dz)

    near = corner(0, 0) * (1.0 - u) + corner(1, 0) * u
    far = corner(0, 1) * (1.0 - u) + corner(1, 1) * u
    return np.clip((near * (1.0 - v) + far * v) * 1.4142135623730951, -1.0, 1.0)


if njit is not None:
    @njit(nogil=True, cache=True)
    def hash_of_one(ix, iz, seed):
        """_hash() of one place. Numba goes on in 64 bits, so each product is cut off."""
        h = np.uint32(ix * np.uint32(0x27D4EB2D)) ^ np.uint32(iz * np.uint32(0x165667B1)) ^ seed
        h = np.uint32((h ^ (h >> np.uint32(15))) * np.uint32(0x85EBCA6B))
        h = np.uint32((h ^ (h >> np.uint32(13))) * np.uint32(0xC2B2AE35))
        return np.uint32(h ^ (h >> np.uint32(16)))

    @njit(nogil=True, cache=True)
    def _add(total, xs, zs, wavelength, seed, weight, is_ridged, directions):
        """Adds [weight] times gradient() at each place to [total], or that as ridged() has it."""
        def corner(ix, iz, x, z):
            to_x, to_z = directions[hash_of_one(ix, iz, seed) & np.uint32(15)]
            return to_x * x + to_z * z

        for i in range(len(xs)):
            x, z = xs[i] / wavelength, zs[i] / wavelength
            fx, fz = np.floor(x), np.floor(z)
            ix, iz = np.uint32(np.int64(fx)), np.uint32(np.int64(fz))
            next_x, next_z = np.uint32(ix + np.uint32(1)), np.uint32(iz + np.uint32(1))
            x, z = x - fx, z - fz
            u = x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
            v = z * z * z * (z * (z * 6.0 - 15.0) + 10.0)
            near = corner(ix, iz, x, z) * (1.0 - u) + corner(next_x, iz, x - 1.0, z) * u
            far = corner(ix, next_z, x, z - 1.0) * (1.0 - u) + corner(next_x, next_z, x - 1.0, z - 1.0) * u
            value = (near * (1.0 - v) + far * v) * 1.4142135623730951
            value = -1.0 if value < -1.0 else 1.0 if value > 1.0 else value
            total[i] += weight * ((1.0 - abs(value)) ** 2 if is_ridged else value)


def _octaves(x, z, seed, channel, wavelength, count, is_ridged):
    total, weight, weights = np.zeros_like(x), 1.0, 0.0
    is_compiled = njit is not None and all(isinstance(v, np.ndarray) and v.dtype == np.float64 for v in (x, z)) and x.shape == z.shape
    if is_compiled:
        shape, total, x, z = x.shape, np.zeros(x.size), x.ravel(), z.ravel()
    for octave in range(count):
        octave_seed = zlib.crc32(f"{seed}:{channel}:{octave}".encode())
        if is_compiled:
            _add(total, x, z, float(wavelength), np.uint32(octave_seed), weight, is_ridged, _DIRECTIONS)
        else:
            value = gradient(x, z, wavelength, octave_seed)
            total += weight * ((1.0 - np.abs(value)) ** 2 if is_ridged else value)
        weights += weight
        weight *= 0.5
        wavelength *= 0.5
    return (total.reshape(shape) if is_compiled else total) / weights


def fractal(x, z, seed, channel, wavelength, count):
    """[count] octaves, each half as long and half as strong; -1 to 1."""
    return _octaves(x, z, seed, channel, wavelength, count, False)


def ridged(x, z, seed, channel, wavelength, count):
    """The same with sharp crests where the noise crosses zero; 0 to 1."""
    return _octaves(x, z, seed, channel, wavelength, count, True)
