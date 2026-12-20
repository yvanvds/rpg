"""Makes a skinned, shaped .glb smaller by storing its vertex data in the
integer types KHR_mesh_quantization allows, for the procedural hair (#211;
docs/DESIGN.md, "Hair and beards").

    quantize(path)

rewrites the GLB at [path] in place:

- every morph target's POSITION as signed 16-bit normalized deltas, sparse:
  only the vertices it moves (each 2 bytes of index and 6 of delta, against
  12 for a float vertex). A step is 1/32767 m, 0.03 mm, so a delta is off by
  at most 0.015 mm per axis. A target that moves a vertex 1 m or more along
  an axis is left in floats;
- NORMAL as signed 16-bit normalized (padded to 8 bytes a vertex), which is
  as fine as the octahedral 16-bit normals Godot draws with;
- TEXCOORD_n as unsigned 16-bit normalized, when every coordinate is within
  0 to 1;
- WEIGHTS_n as unsigned 16-bit normalized, which is what Godot keeps of them,
  each vertex's rounded so they still sum to exactly 1.

The rest (positions, indices, joints, colours, the skin) is copied as it is.
The file names KHR_mesh_quantization in extensionsUsed and
extensionsRequired, as the extension asks when NORMAL or a morph target is
quantized. Godot 4.8 decodes these types but does not list the extension as
supported, so the project registers it (addons/khr_mesh_quantization/,
scripts/gltf/khr_mesh_quantization.gd); without that, the import refuses the
file. Blender's glTF importer reads it as it is.

Pure Python and numpy: no Blender needed. The same input gives the same
bytes.
"""

import json
import struct

import numpy

EXTENSION = "KHR_mesh_quantization"
# glTF component types.
BYTE, UNSIGNED_BYTE, SHORT, UNSIGNED_SHORT, UNSIGNED_INT, FLOAT = 5120, 5121, 5122, 5123, 5125, 5126
DTYPES = {BYTE: numpy.int8, UNSIGNED_BYTE: numpy.uint8, SHORT: numpy.int16, UNSIGNED_SHORT: numpy.uint16,
          UNSIGNED_INT: numpy.uint32, FLOAT: numpy.float32}
NORMALIZED_MAX = {BYTE: 127.0, UNSIGNED_BYTE: 255.0, SHORT: 32767.0, UNSIGNED_SHORT: 65535.0}
COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}
# glTF bufferView targets.
ARRAY_BUFFER = 34962


def read_glb(path):
    """The GLB at [path] as (its JSON, its binary chunk)."""
    with open(path, "rb") as f:
        data = f.read()
    magic, version, _ = struct.unpack_from("<4sII", data, 0)
    json_length, json_kind = struct.unpack_from("<I4s", data, 12)
    if magic != b"glTF" or version != 2 or json_kind != b"JSON":
        raise ValueError(f"{path} is not a glTF 2.0 binary")
    gltf = json.loads(data[20:20 + json_length])
    rest = 20 + json_length
    binary = b""
    if rest < len(data):
        bin_length, bin_kind = struct.unpack_from("<I4s", data, rest)
        if bin_kind != b"BIN\x00":
            raise ValueError(f"{path}: the second chunk is not BIN")
        binary = data[rest + 8:rest + 8 + bin_length]
    return gltf, binary


def write_glb(path, gltf, binary):
    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)  # GLB pads the JSON chunk with spaces
    binary = binary + b"\0" * (-len(binary) % 4)
    total = 12 + 8 + len(text) + 8 + len(binary)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(binary), b"BIN\x00") + binary)


def _view_array(gltf, binary, view_index, component_type, count, components, offset=0):
    """[count] elements of [components] values each, from a bufferView."""
    view = gltf["bufferViews"][view_index]
    dtype = numpy.dtype(DTYPES[component_type]).newbyteorder("<")
    element = dtype.itemsize * components
    stride = view.get("byteStride") or element
    start = view.get("byteOffset", 0) + offset
    raw = numpy.frombuffer(binary, dtype=numpy.uint8, count=stride * (count - 1) + element if count else 0,
                           offset=start)
    rows = numpy.lib.stride_tricks.as_strided(raw, shape=(count, element), strides=(stride, 1)) if count else \
        numpy.zeros((0, element), numpy.uint8)
    return numpy.ascontiguousarray(rows).view(dtype).reshape(count, components)


def accessor_values(gltf, binary, index):
    """Accessor [index]'s elements, as float64 (normalized ones scaled to
    their range), with its sparse substitutions applied."""
    accessor = gltf["accessors"][index]
    components = COMPONENTS[accessor["type"]]
    count = accessor["count"]
    kind = accessor["componentType"]
    scale = NORMALIZED_MAX[kind] if accessor.get("normalized") else 1.0
    if "bufferView" in accessor:
        values = _view_array(gltf, binary, accessor["bufferView"], kind, count, components,
                             accessor.get("byteOffset", 0)).astype(numpy.float64)
    else:
        values = numpy.zeros((count, components))
    sparse = accessor.get("sparse")
    if sparse:
        indices = _view_array(gltf, binary, sparse["indices"]["bufferView"], sparse["indices"]["componentType"],
                              sparse["count"], 1, sparse["indices"].get("byteOffset", 0))[:, 0]
        values[indices.astype(numpy.int64)] = _view_array(gltf, binary, sparse["values"]["bufferView"], kind,
                                                          sparse["count"], components,
                                                          sparse["values"].get("byteOffset", 0))
    if scale != 1.0:
        values = numpy.maximum(values / scale, -1.0)
    return values


class _Buffer:
    """The new binary chunk, and the bufferViews in it."""

    def __init__(self):
        self.data = bytearray()
        self.views = []

    def add(self, raw, stride=None, target=None):
        self.data.extend(b"\0" * (-len(self.data) % 4))
        view = {"buffer": 0, "byteOffset": len(self.data), "byteLength": len(raw)}
        if stride is not None:
            view["byteStride"] = stride
        if target is not None:
            view["target"] = target
        self.data.extend(raw)
        self.views.append(view)
        return len(self.views) - 1


def _normalized(values, kind):
    """[values] (within the type's range) as integers of normalized [kind]."""
    top = NORMALIZED_MAX[kind]
    return numpy.clip(numpy.round(values * top), -top if kind in (BYTE, SHORT) else 0, top).astype(DTYPES[kind])


def _padded(rows, kind):
    """[rows] of integers as a vertex attribute's bytes, each element padded
    to a multiple of 4 bytes (glTF's alignment), and the stride."""
    element = rows.shape[1] * numpy.dtype(DTYPES[kind]).itemsize
    stride = element + (-element % 4)
    out = numpy.zeros((len(rows), stride), numpy.uint8)
    out[:, :element] = rows.astype(numpy.dtype(DTYPES[kind]).newbyteorder("<")).view(numpy.uint8).reshape(
        len(rows), element)
    return out.tobytes(), stride


def _min_max(rows):
    return rows.min(axis=0).tolist(), rows.max(axis=0).tolist()


def _sparse_target(values, buffer):
    """A morph target's POSITION accessor for the float deltas [values]: the
    moved vertices only, in normalized shorts."""
    quantized = _normalized(values, SHORT)
    moved = numpy.flatnonzero(numpy.any(quantized != 0, axis=1))
    if len(moved) == 0:
        moved = numpy.array([0])  # a sparse accessor holds at least one element
    index_kind = UNSIGNED_SHORT if len(values) <= 65536 else UNSIGNED_INT
    indices = buffer.add(moved.astype(numpy.dtype(DTYPES[index_kind]).newbyteorder("<")).tobytes())
    deltas = buffer.add(quantized[moved].astype(numpy.dtype("<i2")).tobytes())
    low, high = _min_max(quantized)
    return {"componentType": SHORT, "normalized": True, "count": len(values), "type": "VEC3", "min": low,
            "max": high, "sparse": {"count": int(len(moved)),
                                    "indices": {"bufferView": indices, "byteOffset": 0, "componentType": index_kind},
                                    "values": {"bufferView": deltas, "byteOffset": 0}}}


def _weights(values):
    """Weights rows as unsigned shorts that sum to exactly 65535: the
    rounding's remainder goes to each vertex's largest weight."""
    total = values.sum(axis=1, keepdims=True)
    values = values / numpy.where(total > 0, total, 1.0)
    quantized = numpy.round(values * 65535.0).astype(numpy.int64)
    largest = numpy.argmax(quantized, axis=1)
    rows = numpy.arange(len(quantized))
    quantized[rows, largest] += 65535 - quantized.sum(axis=1)
    return quantized.astype(numpy.uint16)


def quantize(path):
    """Rewrites the GLB at [path] with its morph targets, normals, UVs and
    weights quantized (see the module's doc). Returns the binary chunk's
    size before and after."""
    gltf, binary = read_glb(path)
    accessors = gltf.get("accessors", [])
    # What each accessor is: a morph target's POSITION, or a primitive's
    # attribute.
    targets, attributes = set(), {}
    for mesh in gltf.get("meshes", []):
        for primitive in mesh["primitives"]:
            for name, index in primitive["attributes"].items():
                attributes[index] = name
            for target in primitive.get("targets", []):
                if "POSITION" in target:
                    targets.add(target["POSITION"])
    buffer = _Buffer()
    replaced = {}
    for index in sorted(targets):
        values = accessor_values(gltf, binary, index)
        if numpy.abs(values).max(initial=0.0) < 1.0:
            replaced[index] = _sparse_target(values, buffer)
    for index, name in sorted(attributes.items()):
        accessor = accessors[index]
        if accessor["componentType"] != FLOAT or "sparse" in accessor:
            continue
        values = accessor_values(gltf, binary, index)
        if name == "NORMAL":
            kind, rows = SHORT, _normalized(values, SHORT)
        elif name.startswith("TEXCOORD_") and values.size and values.min() >= 0.0 and values.max() <= 1.0:
            kind, rows = UNSIGNED_SHORT, _normalized(values, UNSIGNED_SHORT)
        elif name.startswith("WEIGHTS_"):
            kind, rows = UNSIGNED_SHORT, _weights(values)
        else:
            continue
        raw, stride = _padded(rows, kind)
        view = buffer.add(raw, stride, ARRAY_BUFFER)
        replaced[index] = {"bufferView": view, "byteOffset": 0, "componentType": kind, "normalized": True,
                           "count": accessor["count"], "type": accessor["type"]}
    # Every other bufferView still in use is copied over as it was.
    used = set()
    for index, accessor in enumerate(accessors):
        if index in replaced:
            continue
        if "bufferView" in accessor:
            used.add(accessor["bufferView"])
        sparse = accessor.get("sparse")
        if sparse:
            used.update((sparse["indices"]["bufferView"], sparse["values"]["bufferView"]))
    for image in gltf.get("images", []):
        if "bufferView" in image:
            used.add(image["bufferView"])
    moved = {}
    for old in sorted(used):
        view = gltf["bufferViews"][old]
        start = view.get("byteOffset", 0)
        moved[old] = buffer.add(binary[start:start + view["byteLength"]], view.get("byteStride"), view.get("target"))

    def renumber(holder):
        if "bufferView" in holder:
            holder["bufferView"] = moved[holder["bufferView"]]

    for index, accessor in enumerate(accessors):
        if index in replaced:
            accessors[index] = replaced[index]
            continue
        renumber(accessor)
        if "sparse" in accessor:
            renumber(accessor["sparse"]["indices"])
            renumber(accessor["sparse"]["values"])
    for image in gltf.get("images", []):
        renumber(image)
    gltf["bufferViews"] = buffer.views
    gltf["buffers"] = [{"byteLength": len(buffer.data)}]
    for field in ("extensionsUsed", "extensionsRequired"):
        names = gltf.setdefault(field, [])
        if EXTENSION not in names:
            names.append(EXTENSION)
    before = len(binary)
    write_glb(path, gltf, bytes(buffer.data))
    return before, len(buffer.data)
