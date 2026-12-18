"""Build the original Spring Haven indoor room furnishings with Blender 5.1.2.

Run with blender --background --factory-startup --disable-autoexec --threads 1
--python-exit-code 1 --python <this file>. Pass -- --output-dir <dir> --assets <names>
to export selected models separately.
Single-threaded evaluation keeps exported tangents byte-for-byte reproducible.
The generated GLBs use meters, a floor-centered origin and +Z fronts after glTF export.
"""

from argparse import ArgumentParser
from dataclasses import dataclass
import math
from pathlib import Path
import struct
import sys
from tempfile import TemporaryDirectory
import zlib

import bpy
from mathutils import Euler, Vector
import numpy as np


OUTPUT = Path(__file__).resolve().parent.parent / "godot" / "assets" / "indoor_room"
ATTA_CARCASS = OUTPUT / "sources" / "export" / "wardrobe_carcass_shell.stl"
TAU = 2 * math.pi


@dataclass(frozen=True)
class Surface:
    material: bpy.types.Material
    tile: tuple[float, float]


def noise(rng, width, height, cells_x, cells_y):
    """Periodic smooth noise. Anisotropic cells model pores, fibers and wood grain."""
    lattice = rng.uniform(-1.0, 1.0, (cells_y, cells_x))
    x = np.arange(width) * cells_x / width
    y = np.arange(height) * cells_y / height
    xi, yi = x.astype(int), y.astype(int)
    x, y = x - xi, y - yi
    x, y = x * x * (3 - 2 * x), y * y * (3 - 2 * y)
    row = lattice[:, xi] * (1 - x) + lattice[:, (xi + 1) % cells_x] * x
    return row[yi, :] * (1 - y[:, None]) + row[(yi + 1) % cells_y, :] * y[:, None]


def rgb(base, variation):
    return np.asarray(base) + variation[:, :, None] * np.array([1.0, 0.91, 0.79])


def normal_pixels(height, strength):
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    vectors = np.stack((-dx, dy, np.ones_like(dx)), axis=-1)
    vectors /= np.linalg.norm(vectors, axis=-1, keepdims=True)
    return (vectors + 1) * 127.5


def ui_pixels(width=512, height=288):
    """Draw a quiet, original, text-free interface for the laptop screen."""
    y, x = np.meshgrid(np.arange(height, dtype=float), np.arange(width, dtype=float), indexing="ij")
    top, bottom = np.array((19.0, 25.0, 27.0)), np.array((27.0, 35.0, 37.0))
    pixels = top + (bottom - top) * (1.0 - y / (height - 1))[..., None]

    def tint(mask, color, alpha=1.0):
        pixels[mask] = pixels[mask] * (1.0 - alpha) + np.asarray(color, dtype=float) * alpha

    def rect(x0, y0, x1, y1, color, alpha=1.0):
        tint((x >= x0) & (x < x1) & (y >= y0) & (y < y1), color, alpha)

    def rounded(x0, y0, x1, y1, radius, color, alpha=1.0):
        cx, cy = np.clip(x, x0 + radius, x1 - radius), np.clip(y, y0 + radius, y1 - radius)
        mask = ((x >= x0) & (x < x1) & (y >= y0) & (y < y1)
                & ((x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2))
        tint(mask, color, alpha)

    def disc(cx, cy, radius, color, alpha=1.0, inner=0.0):
        distance = (x - cx) ** 2 + (y - cy) ** 2
        tint((distance <= radius ** 2) & (distance >= inner ** 2), color, alpha)

    def segment(x0, y0, x1, y1, width, color, alpha=1.0):
        dx, dy = x1 - x0, y1 - y0
        length = dx * dx + dy * dy
        t = np.clip(((x - x0) * dx + (y - y0) * dy) / length, 0.0, 1.0)
        mask = (x - x0 - t * dx) ** 2 + (y - y0 - t * dy) ** 2 <= (width * 0.5) ** 2
        tint(mask, color, alpha)

    rect(0, 0, width, 30, (25, 33, 35))
    disc(20, 15, 6, (84, 130, 122))
    rounded(40, 10, 100, 20, 5, (46, 58, 60))
    rounded(410, 10, 432, 20, 5, (40, 52, 54))
    rounded(440, 10, 500, 20, 5, (40, 52, 54))
    rect(0, 30, 94, height, (22, 29, 31))
    for row in range(5):
        top_ = 52 + row * 26
        rounded(12, top_, 80, top_ + 12, 6, (50, 88, 82) if row == 0 else (36, 46, 48))
    for left, right in ((110, 318), (330, 500)):
        rounded(left, 48, right, 196, 8, (44, 58, 60))
        rounded(left + 2, 50, right - 2, 194, 7, (25, 34, 36))
        rounded(left, 208, right, 266, 8, (44, 58, 60))
        rounded(left + 2, 210, right - 2, 264, 7, (25, 34, 36))
    rounded(124, 62, 198, 73, 5, (45, 59, 61))
    chart = [(124, 154), (152, 140), (178, 146), (204, 124), (232, 132), (260, 112), (302, 104)]
    for (ax, ay), (bx, by) in zip(chart, chart[1:]):
        segment(ax, ay, bx, by, 2.4, (146, 170, 154))
    for ax, ay in chart:
        disc(ax, ay, 2.4, (188, 204, 186))
    for column in range(4):
        rounded(126 + column * 44, 226 - column * 7, 158 + column * 44, 256, 4, (44, 60, 61))
    disc(414, 112, 36, (38, 52, 54))
    disc(414, 112, 28, (25, 34, 36))
    theta = np.degrees(np.arctan2(y - 112, x - 414))
    distance = (x - 414) ** 2 + (y - 112) ** 2
    tint((distance <= 36 ** 2) & (distance >= 28 ** 2) & (theta >= -200) & (theta <= 55),
         (112, 160, 148))
    disc(414, 112, 4.5, (176, 196, 182))
    rounded(356, 160, 404, 172, 6, (38, 50, 52))
    rounded(424, 160, 472, 172, 6, (46, 60, 62))
    for row in range(3):
        rounded(352, 228 + row * 12, 478 - row * 34, 234 + row * 12, 3, (42, 56, 58))
    return pixels


def image(directory, name, pixels, *, normal=False):
    """Pack a deterministic RGB PNG without a display transform on its pixel values."""
    pixels = np.rint(np.clip(pixels, 0, 255)).astype(np.uint8)
    height, width, channels = pixels.shape
    assert channels == 3

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    path = directory / f"{name}.png"
    rows = b"".join(b"\x00" + row.tobytes() for row in pixels)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">2I5B", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))
    texture = bpy.data.images.load(str(path))
    texture.name = name
    texture.colorspace_settings.name = "Non-Color" if normal else "sRGB"
    texture.pack()
    return texture


def surfaces(directory):
    rng = np.random.default_rng(14279)
    result = {}

    def make(key, label, pixels, tile, roughness, metallic=0.0, bump=None, emission=0.0):
        material = bpy.data.materials.new(label)
        nodes, links = material.node_tree.nodes, material.node_tree.links
        shader = nodes.get("Principled BSDF")
        shader.location = (240, 70)
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
        color = nodes.new("ShaderNodeTexImage")
        color.label = "Original sRGB color"
        color.location = (-520, 120)
        color.image = image(directory, key + "_color", pixels)
        links.new(color.outputs["Color"], shader.inputs["Base Color"])
        if bump is not None:
            normal = nodes.new("ShaderNodeTexImage")
            normal.location = (-520, -220)
            normal.image = bump
            tangent = nodes.new("ShaderNodeNormalMap")
            tangent.location = (-160, -180)
            links.new(normal.outputs["Color"], tangent.inputs["Color"])
            links.new(tangent.outputs["Normal"], shader.inputs["Normal"])
        if emission:
            links.new(color.outputs["Color"], shader.inputs["Emission Color"])
            shader.inputs["Emission Strength"].default_value = emission
        result[key] = Surface(material, tile)

    width, height = 512, 256
    x, y = np.meshgrid(np.arange(width) / width, np.arange(height) / height)
    phase = y + 0.044 * noise(rng, width, height, 3, 5) + 0.018 * np.sin(TAU * (x + 2 * y))
    latewood = (0.5 + 0.5 * np.sin(TAU * (phase * 18 + 0.25 * np.sin(TAU * phase * 6)))) ** 7
    sapwood = noise(rng, width, height, 5, 18)
    pores = np.maximum(noise(rng, width, height, 38, 113), 0) ** 3
    rays = noise(rng, width, height, 94, 32)
    oak_variation = 12 * sapwood - 13 * latewood - 26 * pores + 6 * rays
    oak_normal = image(directory, "oak_normal", normal_pixels(0.50 * pores + 0.26 * latewood, 0.24), normal=True)
    make("oak", "Clear-oiled white oak", rgb((180, 142, 102), oak_variation), (1.15, 0.47), 0.43,
         bump=oak_normal)

    size = 256
    x, y = np.meshgrid(np.arange(size) / size, np.arange(size) / size)
    warp, weft = np.cos(TAU * 32 * x), np.cos(TAU * 32 * y)
    rise = np.cos(TAU * 16 * x) * np.cos(TAU * 16 * y)
    thread = (0.5 + 0.5 * rise) * warp + (0.5 - 0.5 * rise) * weft
    lint = rng.uniform(-1, 1, (size, size))
    slub = noise(rng, size, size, 67, 12) + noise(rng, size, size, 11, 71)
    twill = 4 * (thread + 0.42 * lint)
    linen = 5 * slub + twill + 2 * noise(rng, size, size, 5, 5)
    cloth_normal = image(directory, "woven_thread_normal", normal_pixels(thread + 0.16 * lint, 0.125), normal=True)
    fabrics = [
        ("oat", "Oat woven upholstery", (189, 170, 147), 0.0),
        ("sage", "Sage woven upholstery", (128, 138, 115), 0.0),
        ("clay", "Clay woven upholstery", (156, 100, 78), 0.0),
        ("moss", "Olive woven upholstery", (103, 111, 84), 0.0),
        ("shade", "Natural flax shade", (226, 203, 163), 0.24),
        ("lining", "Shade lining", (242, 222, 189), 0.36),
    ]
    for key, label, color, emission in fabrics:
        make(key, label, rgb(color, linen), (0.115, 0.115), 0.83, bump=cloth_normal, emission=emission)

    patina = 7 * noise(rng, 128, 64, 11, 18) + 5 * noise(rng, 128, 64, 9, 43)
    make("bronze", "Brushed bronze", rgb((115, 88, 59), patina), (0.26, 0.26), 0.36, metallic=0.71)
    matte = 3 * noise(rng, 64, 64, 10, 10)
    make("shadow", "Umber lining and glides", rgb((71, 57, 45), matte), (0.20, 0.20), 0.72)
    make("bulb", "Frosted warm glass", rgb((255, 226, 172), matte), (0.15, 0.15), 0.33, emission=0.9)

    catalog_rng = np.random.default_rng(24019)
    fine_grain = noise(catalog_rng, 256, 256, 54, 76)
    glaze = 5 * noise(catalog_rng, 256, 256, 7, 8) + 7 * fine_grain
    limestone = 8 * noise(catalog_rng, 256, 256, 14, 31) + 11 * fine_grain
    leaflet_x = np.arange(256)[None, :] / 256
    leaflet_y = np.arange(256)[:, None] / 256
    veins = np.maximum(np.cos(TAU * (leaflet_y * 10 - 2 * abs(leaflet_x - 0.5))), 0) ** 5
    make("walnut", "Warm walnut", rgb((130, 86, 59), oak_variation), (1.15, 0.47), 0.40, bump=oak_normal)
    make("reed", "Honey cane", rgb((202, 156, 96), linen), (0.12, 0.15), 0.67)
    make("ink", "Ink blue woven wool", rgb((78, 112, 130), linen), (0.115, 0.115), 0.86, bump=cloth_normal)
    make("cotton", "Ivory woven cotton", rgb((225, 212, 187), linen), (0.115, 0.115), 0.86, bump=cloth_normal)
    make("stone", "Ivory travertine", rgb((207, 187, 155), limestone), (0.55, 0.55), 0.48)
    make("lacquer", "Sage painted wood", rgb((114, 138, 126), 3 * fine_grain), (0.27, 0.27), 0.43)
    make("pot", "Blue-green satin glaze", rgb((65, 120, 113), glaze), (0.34, 0.34), 0.33)
    make("soil", "Granular potting soil", rgb((70, 53, 39), 21 * fine_grain), (0.23, 0.23), 0.96)
    make("leaf", "Forest green leaf", rgb((61, 104, 61), 6 * fine_grain + 9 * veins), (0.18, 0.32), 0.53)
    make("shoot", "Young olive-green leaf", rgb((112, 143, 68), 6 * fine_grain + 9 * veins), (0.18, 0.32), 0.58)
    make("ash", "Pale warm ash cabinet board", rgb((206, 185, 156), 0.58 * oak_variation), (1.45, 1.45), 0.46,
         bump=oak_normal)
    make("alu", "Warm anodized aluminium", rgb((197, 194, 187), 2.0 * fine_grain), (0.30, 0.30), 0.34,
         metallic=0.58)
    make("graphite", "Graphite deck and bezel", rgb((45, 48, 47), 3.0 * fine_grain), (0.09, 0.09), 0.47)
    make("keycap", "Graphite keycaps", rgb((66, 69, 67), 2.2 * fine_grain), (0.045, 0.045), 0.55)
    make("screen", "Original muted UI glass", ui_pixels(), (1.0, 1.0), 0.28, emission=0.55)
    return result


class Model:
    def __init__(self, materials):
        self.materials = materials
        self.points = []
        self.faces = []
        self.styles = []

    def vertex(self, xyz):
        self.points.append(tuple(xyz))
        return len(self.points) - 1

    def face(self, vertices, key, local_uvs, smooth=True):
        self.faces.append(tuple(vertices))
        tile_x, tile_y = self.materials[key].tile
        self.styles.append((key, [(u / tile_x, v / tile_y) for u, v in local_uvs], smooth))

    def mesh(self, name, dimensions):
        lowest = [min(point[i] for point in self.points) for i in range(3)]
        highest = [max(point[i] for point in self.points) for i in range(3)]
        anchor = [(highest[i] + lowest[i]) * 0.5 for i in range(2)] + [lowest[2]]
        factors = [dimensions[i] / (highest[i] - lowest[i]) for i in range(3)]
        assert all(abs(ratio - 1) < 0.07 for ratio in factors), (name, factors)
        points = [tuple((point[i] - anchor[i]) * factors[i] for i in range(3)) for point in self.points]
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points, [], self.faces)
        assert not mesh.validate(verbose=True), name
        mesh.update()
        uv = mesh.uv_layers.new(name="UVMap")
        slots = {}
        for polygon, (key, uvs, smooth) in zip(mesh.polygons, self.styles, strict=True):
            if key not in slots:
                slots[key] = len(mesh.materials)
                mesh.materials.append(self.materials[key].material)
            polygon.material_index = slots[key]
            polygon.use_smooth = smooth
            for index, coord in zip(polygon.loop_indices, uvs, strict=True):
                uv.data[index].uv = coord
        return mesh


def coordinate_frame(center, angles):
    origin = Vector(center)
    rotation = Euler(angles).to_matrix()
    return lambda point: origin + rotation @ Vector(point)


def box(model, center, size, rounding, key, *, angles=(0, 0, 0), grain=0, crown=0.0,
        padded_axis=2, piping_axis=None, piping_offset=0.40, pipe=0.0024, profile=None):
    """Project the six faces onto one smooth rounded box and optionally add a welt seam."""
    half = np.array(size) / 2
    radius = np.minimum(half * 0.97, rounding)
    core = half - radius
    transform = coordinate_frame(center, angles)
    levels = []
    for h, r in zip(half, radius, strict=True):
        if crown or profile or max(radius) > 0.04:
            levels.append([-h, -h + r * 0.26, -h + r * 0.53, -h + r * 0.76, -h + r,
                           -(h - r) / 2, 0, (h - r) / 2, h - r,
                           h - r * 0.76, h - r * 0.53, h - r * 0.26, h])
        else:
            levels.append([-h, -h + r * 0.55, -h + r, 0, h - r, h - r * 0.55, h])
    last = len(levels[0]) - 1

    def local(raw):
        inner = np.clip(raw, -core, core)
        direction = (raw - inner) / radius
        point = inner + direction / np.linalg.norm(direction) * radius
        if crown:
            tangents = [i for i in range(3) if i != padded_axis]
            center_weight = math.prod(max(0, 1 - (point[i] / half[i]) ** 2) for i in tangents)
            point[padded_axis] *= 1 + crown * center_weight
        if profile:
            point = profile(point)
        return point

    indices = {}
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for side in (0, last):
            plane = {}
            for j in range(last + 1):
                for i in range(last + 1):
                    coord = [0, 0, 0]
                    coord[axis], coord[u], coord[v] = side, i, j
                    raw = tuple(levels[a][step] for a, step in enumerate(coord))
                    index_key = tuple(coord)
                    if index_key not in indices:
                        indices[index_key] = model.vertex(transform(local(raw)))
                    uv = (raw[u], raw[v])
                    if key in ("oak", "walnut", "reed") and grain == v:
                        uv = (raw[v], -raw[u])
                    plane[i, j] = (indices[index_key], uv)
            for j in range(last):
                for i in range(last):
                    corners = [plane[i, j], plane[i + 1, j], plane[i + 1, j + 1], plane[i, j + 1]]
                    if side == 0:
                        corners.reverse()
                    polygon, uvs = zip(*corners, strict=True)
                    model.face(polygon, key, uvs)

    if piping_axis is None:
        return
    axis = piping_axis
    u, v = (axis + 1) % 3, (axis + 2) % 3
    outline = ([(item, -half[v]) for item in levels[u][:-1]]
               + [(half[u], item) for item in levels[v][:-1]]
               + [(item, half[v]) for item in reversed(levels[u][1:])]
               + [(-half[u], item) for item in reversed(levels[v][1:])])
    path = []
    for a, b in outline:
        raw = np.zeros(3)
        raw[axis], raw[u], raw[v] = half[axis] * piping_offset, a, b
        path.append(transform(local(raw)))
    up = transform(np.eye(3)[axis]) - transform((0, 0, 0))
    welt(model, path, up, pipe, key)


def welt(model, path, up, radius, key):
    count = len(path)
    rings = []
    distance = [0.0]
    for i, center in enumerate(path):
        tangent = (path[(i + 1) % count] - path[i - 1]).normalized()
        cross = tangent.cross(up).normalized()
        normal = cross.cross(tangent).normalized()
        rings.append([model.vertex(center + radius * (math.cos(TAU * j / 6) * cross
                                                      + math.sin(TAU * j / 6) * normal)) for j in range(6)])
        distance.append(distance[-1] + (path[(i + 1) % count] - center).length)
    for i, ring in enumerate(rings):
        adjacent = rings[(i + 1) % count]
        for j in range(6):
            k = (j + 1) % 6
            model.face((ring[j], adjacent[j], adjacent[k], ring[k]), key,
                       ((distance[i], radius * TAU * j / 6), (distance[i + 1], radius * TAU * j / 6),
                        (distance[i + 1], radius * TAU * (j + 1) / 6), (distance[i], radius * TAU * (j + 1) / 6)))


def turned(model, center, profile, key, *, segments=48, caps=True, grain_z=False, lean=(0, 0),
           band_materials=None):
    """Loft an elliptical profile, including small fillets at visible edges."""
    cx, cy, cz = center
    rings = []
    for z, rx, ry in profile:
        points = [(rx * math.cos(TAU * i / segments), ry * math.sin(TAU * i / segments)) for i in range(segments)]
        indices = [model.vertex((cx + x + lean[0] * z, cy + y + lean[1] * z, cz + z)) for x, y in points]
        rings.append((indices, points))
    perimeter = max(TAU * math.sqrt((rx * rx + ry * ry) * 0.5) for _, rx, ry in profile)
    for band, ((low, _), (high, _)) in enumerate(zip(rings, rings[1:])):
        z0, z1 = profile[band][0], profile[band + 1][0]
        material = key if band_materials is None else band_materials[band]
        for i in range(segments):
            j = (i + 1) % segments
            u0, u1 = perimeter * i / segments, perimeter * (i + 1) / segments
            uv = ((u0, z0), (u1, z0), (u1, z1), (u0, z1))
            if grain_z:
                uv = [(z, -u) for u, z in uv]
            model.face((low[i], low[j], high[j], high[i]), material, uv)
    if caps:
        for index, clockwise in ((0, True), (-1, False)):
            ids, uvs = rings[index]
            z = profile[index][0]
            middle = model.vertex((cx + lean[0] * z, cy + lean[1] * z, cz + z))
            for i in range(segments):
                j = (i + 1) % segments
                first, second = (j, i) if clockwise else (i, j)
                model.face((middle, ids[first], ids[second]), key, ((0, 0), uvs[first], uvs[second]), smooth=False)


def oak_rail(model, start, end, width, thickness, rounding=0.013, *, key="oak"):
    start, end = Vector(start), Vector(end)
    direction = end - start
    angles = direction.to_track_quat("Z", "Y").to_euler()
    box(model, (start + end) / 2, (width, thickness, direction.length), rounding, key, angles=angles, grain=2)


def sofa(model):
    for x in (-0.838, 0.838):
        for y in (-0.326, 0.326):
            turned(model, (x, y, 0), [(0, 0.028, 0.028), (0.005, 0.03, 0.03),
                                      (0.118, 0.045, 0.045), (0.146, 0.042, 0.042)],
                   "oak", segments=18, grain_z=True, lean=(-math.copysign(0.19, x), -math.copysign(0.12, y)))
    box(model, (0, 0, 0.144), (2.00, 0.866, 0.061), 0.025, "oak")
    box(model, (0, -0.004, 0.235), (2.04, 0.912, 0.216), (0.071, 0.082, 0.060), "oat")
    box(model, (0, 0.339, 0.528), (2.012, 0.213, 0.692), (0.091, 0.067, 0.082), "oat",
        angles=(-0.033, 0, 0))

    def arm(point):
        point[2] += 0.115 * point[1] + 0.006 * math.cos(point[1] * 5)
        return point

    for side in (-1, 1):
        box(model, (side * 0.934, -0.019, 0.416), (0.212, 0.872, 0.433),
            (0.084, 0.094, 0.101), "oat", profile=arm)
        box(model, (side * 0.418, -0.096, 0.374), (0.826, 0.670, 0.161),
            (0.063, 0.071, 0.048), "oat", crown=0.11, piping_axis=2)
        box(model, (side * 0.420, 0.218, 0.616), (0.837, 0.206, 0.480),
            (0.081, 0.070, 0.072), "oat", angles=(-0.19, 0, side * 0.012),
            crown=0.12, padded_axis=1, piping_axis=1, piping_offset=0.14)
    box(model, (-0.622, -0.031, 0.599), (0.346, 0.133, 0.338), (0.058, 0.046, 0.059), "clay",
        angles=(-0.27, -0.27, 0.18), padded_axis=1, crown=0.23, piping_axis=1, piping_offset=0.0, pipe=0.0019)
    box(model, (0.585, -0.038, 0.583), (0.365, 0.142, 0.289), (0.057, 0.048, 0.055), "moss",
        angles=(-0.32, 0.24, -0.28), padded_axis=1, crown=0.20, piping_axis=1, piping_offset=0.0, pipe=0.0018)


def coffee_table(model):
    turned(model, (0, 0, 0), [(0.348, 0.362, 0.224), (0.357, 0.379, 0.239),
                               (0.371, 0.381, 0.242)], "oak", segments=64)
    for x, y in ((-0.242, -0.129), (0.242, -0.129), (0, 0.199)):
        lean = (-0.20 * math.copysign(1, x) if x else 0, -0.23 * math.copysign(1, y))
        turned(model, (x, y, 0), [(0.000, 0.019, 0.019), (0.004, 0.022, 0.022),
                                  (0.303, 0.035, 0.035), (0.352, 0.046, 0.046),
                                  (0.366, 0.046, 0.046)], "oak", segments=22, grain_z=True, lean=lean)
    turned(model, (0, 0, 0), [(0.365, 0.443, 0.283), (0.369, 0.459, 0.299),
                               (0.381, 0.479, 0.319), (0.391, 0.485, 0.325),
                               (0.400, 0.485, 0.325), (0.412, 0.480, 0.320),
                               (0.418, 0.472, 0.312), (0.420, 0.463, 0.303)],
           "oak", segments=80)


def lounge_chair(model):
    for side in (-1, 1):
        x = side * 0.352
        oak_rail(model, (side * 0.372, -0.341, 0.024), (x, -0.281, 0.585), 0.048, 0.062)
        oak_rail(model, (side * 0.366, 0.352, 0.025), (x, 0.256, 0.580), 0.054, 0.072)
        oak_rail(model, (x, -0.293, 0.388), (x, 0.285, 0.344), 0.059, 0.052)
        box(model, (x, -0.025, 0.600), (0.096, 0.655, 0.052), (0.027, 0.046, 0.023),
            "oak", angles=(-0.034, 0, 0), grain=1)
        for y in (-0.341, 0.352):
            box(model, (side * 0.369, y, 0.017), (0.042, 0.053, 0.021), 0.007, "shadow")
    box(model, (0, -0.032, 0.357), (0.675, 0.650, 0.058), 0.023, "oak", angles=(-0.073, 0, 0))
    box(model, (0, 0.338, 0.608), (0.674, 0.116, 0.421), 0.038, "oak", angles=(-0.21, 0, 0))
    box(model, (0, -0.050, 0.418), (0.668, 0.643, 0.126), (0.068, 0.069, 0.042),
        "sage", angles=(-0.073, 0, 0), crown=0.11, piping_axis=2)
    box(model, (0, 0.248, 0.630), (0.644, 0.169, 0.449), (0.080, 0.058, 0.073), "sage",
        angles=(-0.21, 0, 0), padded_axis=1, crown=0.14, piping_axis=1, piping_offset=0.0)


def floor_lamp(model):
    turned(model, (0, 0, 0), [(0.000, 0.135, 0.135), (0.004, 0.146, 0.146), (0.010, 0.150, 0.150),
                               (0.029, 0.150, 0.150), (0.040, 0.141, 0.141), (0.044, 0.129, 0.129)], "bronze")
    turned(model, (0, 0, 0), [(0.042, 0.028, 0.028), (0.050, 0.028, 0.028), (0.060, 0.018, 0.018),
                               (0.085, 0.013, 0.013), (1.347, 0.0105, 0.0105),
                               (1.355, 0.020, 0.020), (1.395, 0.020, 0.020)], "bronze", segments=28)
    turned(model, (0, 0, 0), [(1.385, 0.017, 0.017), (1.403, 0.025, 0.025), (1.429, 0.030, 0.030),
                               (1.453, 0.026, 0.026), (1.470, 0.014, 0.014), (1.477, 0.003, 0.003)],
           "bulb", segments=28)
    for step in range(3):
        angle = TAU * step / 3
        vector = Vector((math.cos(angle), math.sin(angle), 0))
        direction = vector * 0.19 + Vector((0, 0, 0.013))
        center = vector * 0.107 + Vector((0, 0, 1.290))
        box(model, center, (0.0045, 0.0045, direction.length), 0.002, "bronze",
            angles=direction.to_track_quat("Z", "Y").to_euler())
    turned(model, (0, 0, 0), [(1.260, 0.221, 0.221), (1.258, 0.227, 0.227), (1.262, 0.230, 0.230),
                               (1.270, 0.229, 0.229), (1.540, 0.173, 0.173), (1.547, 0.173, 0.173),
                               (1.550, 0.169, 0.169), (1.547, 0.164, 0.164), (1.540, 0.165, 0.165),
                               (1.270, 0.221, 0.221), (1.260, 0.221, 0.221)],
           "shade", segments=80, caps=False,
           band_materials=["shade"] * 7 + ["lining"] * 3)


def sideboard(model):
    for x in (-0.585, 0.585):
        for y in (-0.127, 0.127):
            turned(model, (x, y, 0), [(0, 0.018, 0.018), (0.004, 0.022, 0.022),
                                      (0.121, 0.026, 0.026), (0.151, 0.032, 0.032)],
                   "oak", segments=20, grain_z=True,
                   lean=(-math.copysign(0.22, x), -math.copysign(0.19, y)))
    box(model, (0, 0.004, 0.388), (1.395, 0.359, 0.498), 0.011, "shadow")
    for x in (-0.709, 0.709):
        box(model, (x, 0, 0.399), (0.032, 0.416, 0.527), 0.010, "oak", grain=2)
    box(model, (0, 0.001, 0.149), (1.438, 0.413, 0.043), 0.012, "oak")
    box(model, (0, 0.001, 0.657), (1.450, 0.418, 0.046), 0.013, "oak")
    box(model, (0, 0.195, 0.400), (1.414, 0.025, 0.490), 0.005, "oak")
    box(model, (-0.445, -0.189, 0.404), (0.469, 0.028, 0.452), 0.005, "oak", grain=2)
    for i in range(19):
        x = -0.445 + (i - 9) * 0.0242
        box(model, (x, -0.199, 0.404), (0.0225, 0.013, 0.440), (0.0045, 0.005, 0.004), "oak", grain=2)
    for z in (0.251, 0.402, 0.553):
        box(model, (0.003, -0.189, z), (0.409, 0.029, 0.144), 0.006, "oak")
        box(model, (0.003, -0.208, z + 0.039), (0.100, 0.015, 0.009), 0.004, "bronze")
    box(model, (0.445, -0.189, 0.404), (0.464, 0.029, 0.452), 0.006, "oak", grain=2)
    for x in (-0.254, 0.254):
        box(model, (x, -0.211, 0.530), (0.009, 0.018, 0.101), 0.004, "bronze")


def rattan_chair(model):
    for x in (-0.236, 0.236):
        oak_rail(model, (x * 1.07, -0.305, 0), (x, -0.233, 0.423), 0.042, 0.041)
        oak_rail(model, (x * 1.10, 0.275, 0), (x, 0.289, 0.582), 0.042, 0.038)
        oak_rail(model, (x, -0.224, 0.342), (x, 0.267, 0.326), 0.040, 0.042)
    box(model, (0, -0.010, 0.397), (0.586, 0.552, 0.052), 0.023, "oak")
    box(model, (0, -0.020, 0.440), (0.571, 0.523, 0.090), 0.039, "cotton",
        crown=0.10, piping_axis=2)

    def back(x, height):
        return Vector((x, 0.281 + 0.33 * height, 0.636 + height))

    rim_x, rim_z = 0.307, 0.187
    outline = [back(rim_x * math.cos(TAU * i / 64), rim_z * math.sin(TAU * i / 64)) for i in range(64)]
    welt(model, outline, Vector((0, 1, -0.33)).normalized(), 0.017, "oak")
    # Actual gaps between the cane strips keep the back open from either side.
    for column in range(-8, 9):
        x = column * 0.033
        edge = rim_z * math.sqrt(1 - (x / rim_x) ** 2)
        oak_rail(model, back(x, -edge), back(x, edge), 0.010, 0.009, 0.0025, key="reed")
    for row in range(-5, 6):
        height = row * 0.030
        edge = rim_x * math.sqrt(1 - (height / rim_z) ** 2)
        spacing = Vector((0, 0.006, 0))
        oak_rail(model, back(-edge, height) + spacing, back(edge, height) + spacing,
                 0.009, 0.010, 0.0025, key="reed")


def round_pouf(model):
    turned(model, (0, 0, 0), [(0, 0.206, 0.206), (0.043, 0.211, 0.211)], "shadow")
    turned(model, (0, 0, 0), [(0.029, 0.199, 0.199), (0.042, 0.225, 0.225),
                             (0.079, 0.251, 0.251), (0.156, 0.260, 0.260),
                             (0.294, 0.260, 0.260), (0.338, 0.254, 0.254),
                             (0.371, 0.230, 0.230), (0.390, 0.178, 0.178),
                             (0.400, 0.041, 0.041)], "clay", segments=64)
    path = [Vector((0.256 * math.cos(TAU * i / 64), 0.256 * math.sin(TAU * i / 64), 0.326))
            for i in range(64)]
    welt(model, path, Vector((0, 0, 1)), 0.0028, "oat")


def round_side_table(model):
    for index in range(3):
        angle = TAU * index / 3 + math.pi / 6
        radial = Vector((math.cos(angle), math.sin(angle), 0))
        oak_rail(model, radial * 0.192, radial * 0.133 + Vector((0, 0, 0.482)),
                 0.031, 0.031, 0.007, key="walnut")
        oak_rail(model, radial * 0.150 + Vector((0, 0, 0.329)), Vector((0, 0, 0.348)),
                 0.023, 0.023, 0.005, key="walnut")
    turned(model, (0, 0, 0), [(0.452, 0.178, 0.178), (0.485, 0.195, 0.195)], "walnut")
    turned(model, (0, 0, 0), [(0.481, 0.233, 0.233), (0.491, 0.248, 0.248),
                             (0.500, 0.250, 0.250), (0.511, 0.248, 0.248),
                             (0.520, 0.239, 0.239)], "stone", segments=80)


def writing_desk(model):
    for x in (-0.527, 0.527):
        for y in (-0.206, 0.206):
            turned(model, (x, y, 0), [(0, 0.016, 0.016), (0.043, 0.017, 0.017),
                                     (0.621, 0.031, 0.031), (0.739, 0.032, 0.032)],
                   "walnut", segments=20, grain_z=True,
                   lean=(-math.copysign(0.044, x), -math.copysign(0.025, y)))
        box(model, (x * 0.95, 0, 0.682), (0.044, 0.447, 0.065), 0.010, "walnut")
    box(model, (0, 0.187, 0.655), (1.051, 0.056, 0.118), 0.012, "walnut")
    box(model, (-0.307, -0.051, 0.662), (0.375, 0.381, 0.099), 0.012, "walnut")
    box(model, (-0.307, -0.243, 0.659), (0.360, 0.035, 0.082), 0.011, "lacquer")
    box(model, (-0.307, -0.267, 0.665), (0.098, 0.017, 0.012), 0.005, "bronze")
    box(model, (0, 0, 0.736), (1.270, 0.580, 0.048), 0.021, "walnut")


def open_bookcase(model):
    for x in (-0.371, 0.371):
        for y in (-0.136, 0.136):
            box(model, (x, y, 0.785), (0.038, 0.046, 1.570), 0.010, "oak", grain=2)
    for z in (0.102, 0.440, 0.795, 1.153, 1.548):
        box(model, (0, 0, z), (0.744, 0.320, 0.043), 0.009, "oak")
        if z < 1.548:
            box(model, (0, 0.139, z + 0.051), (0.725, 0.023, 0.070), 0.007, "oak")
    # Book blocks sit inside their covers to expose the cream fore-edges along the top.
    for shelf, left, books in (
        (0.102, -0.273, [(0.055, 0.190, "lacquer"), (0.042, 0.215, "clay"), (0.053, 0.177, "ink")]),
        (0.440, 0.035, [(0.059, 0.247, "ink"), (0.060, 0.218, "moss"), (0.039, 0.235, "clay")]),
        (0.795, -0.202, [(0.046, 0.198, "clay"), (0.062, 0.254, "ink"), (0.040, 0.230, "lacquer")]),
    ):
        for width, height, cover in books:
            x, z = left + width / 2, shelf + 0.021 + height / 2
            box(model, (x, -0.009, z), (width - 0.009, 0.177, height - 0.010), 0.003, "cotton")
            box(model, (x, -0.102, z), (width, 0.012, height), 0.003, cover)
            for side in (-1, 1):
                box(model, (x + side * (width / 2 - 0.002), -0.012, z),
                    (0.004, 0.187, height), 0.0015, cover)
            left += width + 0.006
    for z, cover, shift in ((0.827, "moss", 0), (0.849, "clay", 0.018)):
        box(model, (0.167 + shift, -0.022, z), (0.218, 0.141, 0.020), 0.005, cover)
    turned(model, (0.202, 0.025, 1.173), [(0, 0.043, 0.043), (0.024, 0.059, 0.059),
                                          (0.078, 0.058, 0.058), (0.119, 0.030, 0.030),
                                          (0.145, 0.029, 0.029)], "pot", segments=32)


def single_bed(model):
    for x in (-0.452, 0.452):
        box(model, (x, 0.968, 0.450), (0.067, 0.103, 0.900), 0.022, "oak", grain=2)
        box(model, (x, -0.945, 0.162), (0.065, 0.075, 0.324), 0.017, "oak", grain=2)
        box(model, (x, -0.005, 0.255), (0.073, 1.942, 0.126), 0.019, "oak", grain=1)
    box(model, (0, -0.979, 0.250), (1.020, 0.102, 0.143), 0.028, "oak")
    box(model, (0, 0.973, 0.646), (0.916, 0.114, 0.464), (0.047, 0.029, 0.048), "oak")
    box(model, (0, 0.908, 0.651), (0.851, 0.085, 0.370), (0.067, 0.039, 0.064),
        "ink", crown=0.13, padded_axis=1, piping_axis=1)
    box(model, (0, -0.017, 0.365), (0.948, 1.876, 0.195), 0.046, "cotton",
        piping_axis=2, piping_offset=-0.44)

    def duvet(point):
        point[2] += 0.012 * math.sin(19 * point[1] + 7 * point[0]) + 0.009 * math.cos(26 * point[0])
        point[2] -= 0.045 * (abs(point[0]) / 0.497) ** 5
        return point

    box(model, (0, -0.263, 0.461), (0.994, 1.442, 0.139), (0.070, 0.083, 0.047),
        "ink", crown=0.21, profile=duvet)
    box(model, (0, 0.398, 0.516), (0.928, 0.171, 0.061), 0.028, "cotton", angles=(0, 0, 0.017))
    box(model, (-0.050, 0.704, 0.516), (0.594, 0.370, 0.123), (0.076, 0.077, 0.051),
        "cotton", angles=(0.089, -0.068, 0.062), crown=0.21, piping_axis=2)


def nightstand(model):
    for x in (-0.155, 0.155):
        for y in (-0.128, 0.128):
            turned(model, (x, y, 0), [(0, 0.015, 0.015), (0.136, 0.023, 0.023)], "walnut",
                   segments=20, grain_z=True, lean=(-math.copysign(0.15, x), -math.copysign(0.10, y)))
    box(model, (0, 0.003, 0.310), (0.418, 0.347, 0.374), 0.028, "walnut")
    box(model, (0, 0, 0.494), (0.440, 0.390, 0.052), 0.016, "walnut")
    for z, height in ((0.232, 0.189), (0.401, 0.132)):
        box(model, (0, -0.169, z), (0.364, 0.028, height), 0.012, "lacquer")
        box(model, (0, -0.187, z + 0.015), (0.064, 0.015, 0.012), 0.005, "bronze")


def ceramic_planter(model):
    turned(model, (0, 0, 0), [(0, 0.126, 0.122), (0.012, 0.149, 0.147),
                             (0.051, 0.168, 0.164), (0.143, 0.208, 0.202),
                             (0.223, 0.219, 0.212), (0.297, 0.203, 0.198),
                             (0.329, 0.190, 0.185), (0.350, 0.195, 0.190),
                             (0.363, 0.188, 0.183), (0.362, 0.172, 0.167),
                             (0.321, 0.170, 0.165)], "pot", segments=64, caps=False)
    turned(model, (0, 0, 0), [(0.315, 0.170, 0.165), (0.327, 0.170, 0.165)], "soil")
    for angle, reach, height, length, width, key in (
        (0.35, 0.077, 0.554, 0.150, 0.047, "leaf"),
        (1.42, 0.075, 0.578, 0.129, 0.049, "leaf"),
        (2.27, 0.045, 0.646, 0.143, 0.047, "shoot"),
        (3.04, 0.079, 0.552, 0.137, 0.048, "leaf"),
        (4.32, 0.055, 0.616, 0.153, 0.053, "leaf"),
        (5.41, 0.061, 0.514, 0.153, 0.048, "shoot"),
        (0.85, 0.033, 0.696, 0.104, 0.038, "shoot"),
        (3.63, 0.026, 0.699, 0.090, 0.035, "leaf"),
    ):
        out = Vector((math.cos(angle), math.sin(angle), 0))
        across = Vector((-out.y, out.x, 0))
        joint = out * reach + Vector((0, 0, height))
        oak_rail(model, out * 0.019 + Vector((0, 0, 0.322)), joint,
                 0.007, 0.007, 0.002, key="shoot")
        previous = None
        for step in range(9):
            t = step / 8
            spread = width * max(0.012, math.sin(math.pi * t) ** 0.83)
            spine = joint + out * (length * t) + Vector((0, 0, length * (1.58 * t - 0.77 * t * t)))
            row = [model.vertex(spine + across * (spread * side)
                                - Vector((0, 0, 0.40 * spread * abs(side)))) for side in (-1, 0, 1)]
            if previous is not None:
                for edge in range(2):
                    u0, u1 = 0.09 * edge, 0.09 * (edge + 1)
                    v0, v1 = length * (step - 1) / 8, length * t
                    model.face((previous[edge], row[edge], row[edge + 1], previous[edge + 1]), key,
                               ((u0, v0), (u0, v1), (u1, v1), (u1, v0)))
            previous = row


def atta_shell(model, path):
    """Load the Atta-built wardrobe shell (binary STL, metres, Z-up, open toward -Y)."""
    if not path.is_file():
        raise RuntimeError(f"Atta carcass STL is missing: {path}. Rebuild it from "
                           "godot/assets/indoor_room/sources/wardrobe_carcass_atta_spec.json")
    data = path.read_bytes()
    if len(data) < 84:
        raise RuntimeError(f"Atta carcass STL is truncated: {path}")
    count = struct.unpack_from("<I", data, 80)[0]
    if len(data) != 84 + count * 50:
        raise RuntimeError(f"Atta carcass STL must be binary: {path}")
    triangles = []
    for index in range(count):
        base = 84 + index * 50 + 12
        triangles.append(tuple(struct.unpack_from("<3f", data, base + step * 12) for step in range(3)))
    lowest = [min(point[axis] for triangle in triangles for point in triangle) for axis in range(3)]
    highest = [max(point[axis] for triangle in triangles for point in triangle) for axis in range(3)]
    size = [highest[axis] - lowest[axis] for axis in range(3)]
    scale = 1.0 if size[0] < 10.0 else 0.001
    assert abs(size[0] * scale - 1.40) < 0.01, size
    assert abs(size[1] * scale - 0.56) < 0.01, size
    assert abs(size[2] * scale - 2.12) < 0.01, size
    assert abs(lowest[2] * scale) < 0.005 and abs((highest[0] + lowest[0]) * scale) < 0.01
    assert abs((highest[1] + lowest[1]) * scale) < 0.01
    shared = {}
    for triangle in triangles:
        points = [tuple(float(coord) * scale for coord in point) for point in triangle]
        normal = (Vector(points[1]) - Vector(points[0])).cross(Vector(points[2]) - Vector(points[0]))
        if normal.length < 1e-12:
            continue
        normal.normalize()
        axis = max(range(3), key=lambda index: abs(normal[index]))
        uvs = []
        for point in points:
            if axis == 0:
                uvs.append((point[2], point[1]))
            elif axis == 1:
                uvs.append((point[2], point[0]))
            else:
                uvs.append((point[0], point[1]))
        face = []
        for point in points:
            key = tuple(round(coord, 6) for coord in point)
            if key not in shared:
                shared[key] = model.vertex(point)
            face.append(shared[key])
        model.face(face, "oak", uvs, smooth=False)


def hanging_garment(model, x, shoulder, width, length, key, yaw):
    """A simple original hanger with shoulders, body and sleeves."""
    y = -0.02
    oak_rail(model, (x, y, 1.842), (x - width * 0.5, y, shoulder - 0.008), 0.005, 0.005, 0.0018, key="bronze")
    oak_rail(model, (x, y, 1.842), (x + width * 0.5, y, shoulder - 0.008), 0.005, 0.005, 0.0018, key="bronze")
    oak_rail(model, (x - width * 0.5, y, shoulder - 0.008), (x + width * 0.5, y, shoulder - 0.008),
             0.007, 0.007, 0.0025, key="bronze")
    box(model, (x, y, shoulder - 0.028), (width + 0.018, 0.034, 0.055), (0.014, 0.010, 0.012), key,
        angles=(0, 0, yaw))
    box(model, (x, y, shoulder - 0.02 - length * 0.5), (width, 0.030, length), (0.014, 0.009, 0.012), key,
        angles=(0, 0, yaw))
    for side in (-1, 1):
        box(model, (x + side * (width * 0.5 + 0.004), y, shoulder - 0.13), (0.048, 0.028, 0.235),
            (0.012, 0.008, 0.010), key, angles=(0, -side * 0.16, yaw))


def folded_stack(model, x, shelf, keys, yaw):
    for layer, key in enumerate(keys):
        box(model, (x, 0.005, shelf + 0.017 + layer * 0.034), (0.30, 0.235, 0.030),
            (0.006, 0.006, 0.004), key, angles=(0, 0, yaw + 0.015 * layer))


def wardrobe_carcass(model):
    atta_shell(model, ATTA_CARCASS)
    for side in (-1, 1):
        box(model, (side * 0.678, -0.266, 1.07), (0.044, 0.028, 2.00), (0.004, 0.006, 0.004), "oak", grain=2)
    box(model, (0, -0.266, 2.045), (1.312, 0.028, 0.050), 0.004, "oak")
    box(model, (0, -0.266, 0.1075), (1.312, 0.028, 0.075), 0.004, "oak")
    oak_rail(model, (-0.645, -0.02, 1.842), (-0.035, -0.02, 1.842), 0.026, 0.026, 0.0125, key="bronze")
    for x in (-0.655, -0.025):
        box(model, (x, -0.02, 1.842), (0.020, 0.060, 0.055), 0.006, "bronze")
    hanging_garment(model, -0.50, 1.805, 0.200, 0.60, "cotton", 0.03)
    hanging_garment(model, -0.34, 1.805, 0.215, 0.66, "ink", -0.02)
    hanging_garment(model, -0.18, 1.805, 0.205, 0.56, "moss", 0.04)
    folded_stack(model, 0.20, 0.662, ("cotton", "clay", "cotton"), 0.05)
    folded_stack(model, 0.47, 0.662, ("moss", "ink"), -0.08)
    folded_stack(model, 0.33, 1.022, ("clay", "cotton", "sage"), 0.03)
    folded_stack(model, 0.24, 1.382, ("ink", "moss"), -0.04)


def wardrobe_panel(model):
    """A reusable 0.704 x 0.032 x 1.98 sliding panel with a recessed finger pull."""
    box(model, (0, 0.009, 0.99), (0.704, 0.014, 1.98), 0.002, "ash")
    for side in (-1, 1):
        box(model, (side * 0.336, -0.013, 0.99), (0.032, 0.006, 1.98), (0.003, 0.0015, 0.003), "ash")
    box(model, (0, -0.013, 1.964), (0.640, 0.006, 0.032), (0.003, 0.0015, 0.003), "ash")
    box(model, (0, -0.013, 0.016), (0.640, 0.006, 0.032), (0.003, 0.0015, 0.003), "ash")
    box(model, (0, -0.004, 0.596), (0.640, 0.012, 1.128), (0.0015, 0.0015, 0.0015), "ash")
    box(model, (0, -0.004, 1.574), (0.640, 0.012, 0.748), (0.0015, 0.0015, 0.0015), "ash")
    for side in (-1, 1):
        box(model, (side * 0.185, -0.004, 1.18), (0.270, 0.012, 0.040), (0.0015, 0.0015, 0.0015), "ash")
    pocket = [(-0.05, 0.0018, 1.16), (0.05, 0.0018, 1.16), (0.05, 0.0018, 1.20), (-0.05, 0.0018, 1.20)]
    model.face(tuple(model.vertex(point) for point in pocket), "shadow",
               ((0, 0), (1, 0), (1, 1), (0, 1)), smooth=False)
    box(model, (0, -0.0095, 1.18), (0.072, 0.007, 0.014), (0.003, 0.002, 0.003), "bronze")


def keycap(model, center_x, center_y, width, depth, bottom, top, key):
    inset = 0.0011
    half_width, half_depth = width * 0.5, depth * 0.5
    low = ((-half_width, -half_depth), (half_width, -half_depth),
           (half_width, half_depth), (-half_width, half_depth))
    high = ((-half_width + inset, -half_depth + inset), (half_width - inset, -half_depth + inset),
            (half_width - inset, half_depth - inset), (-half_width + inset, half_depth - inset))
    low_ids = [model.vertex((center_x + x, center_y + y, bottom)) for x, y in low]
    high_ids = [model.vertex((center_x + x, center_y + y, top)) for x, y in high]
    for index in range(4):
        nxt = (index + 1) % 4
        model.face((low_ids[index], low_ids[nxt], high_ids[nxt], high_ids[index]), key,
                   ((low[index][0], bottom), (low[nxt][0], bottom),
                    (high[nxt][0], top), (high[index][0], top)), smooth=False)
    model.face(tuple(high_ids), key, tuple(high), smooth=False)


def open_laptop(model):
    """A modern open laptop, keyboard forward and the screen facing -Y (the +Z game front)."""
    for x in (-0.135, 0.135):
        for y in (-0.086, 0.084):
            box(model, (x, y, 0.00125), (0.014, 0.010, 0.0025), (0.002, 0.002, 0.001), "graphite")
    box(model, (0, -0.002, 0.009), (0.32, 0.190, 0.013), (0.007, 0.007, 0.0035), "alu")
    for x0, x1, y0, y1 in ((-0.144, 0.144, -0.043, 0.053), (-0.048, 0.048, -0.088, -0.048)):
        corners = [(x0, y0, 0.01565), (x1, y0, 0.01565), (x1, y1, 0.01565), (x0, y1, 0.01565)]
        model.face(tuple(model.vertex(point) for point in corners), "graphite",
                   ((x0, y0), (x1, y0), (x1, y1), (x0, y1)), smooth=False)
    pitch, key_width, key_depth = 0.0205, 0.0173, 0.0148
    for row_y, count in ((0.044, 13), (0.0275, 12), (0.011, 12), (-0.0055, 11)):
        start = -((count - 1) * pitch + key_width) * 0.5
        for index in range(count):
            keycap(model, start + index * pitch + key_width * 0.5, row_y, key_width, key_depth,
                   0.01565, 0.0186, "keycap")
    cursor = -0.107
    for _ in range(3):
        keycap(model, cursor + key_width * 0.5, -0.022, key_width, key_depth, 0.01565, 0.0186, "keycap")
        cursor += pitch
    keycap(model, cursor + 0.0455, -0.022, 0.091, key_depth, 0.01565, 0.0186, "keycap")
    cursor += 0.091 + 0.0032
    for _ in range(3):
        keycap(model, cursor + key_width * 0.5, -0.022, key_width, key_depth, 0.01565, 0.0186, "keycap")
        cursor += pitch
    oak_rail(model, (-0.15, 0.088, 0.0125), (0.15, 0.088, 0.0125), 0.011, 0.011, 0.005, key="graphite")
    lean = math.radians(10)
    up = Vector((0.0, math.sin(lean), math.cos(lean)))
    out = Vector((0.0, -math.cos(lean), math.sin(lean)))
    hinge = Vector((0.0, 0.089, 0.0125))

    def lid(x, along, thickness):
        return hinge + Vector((x, 0.0, 0.0)) + up * along + out * thickness

    box(model, hinge + up * 0.093, (0.32, 0.009, 0.186), (0.007, 0.0035, 0.007), "alu",
        angles=(-lean, 0, 0))
    for key, half_width, low, high, offset in (
        ("graphite", 0.146, 0.008, 0.180, 0.0047),
        ("screen", 0.142, 0.014, 0.174, 0.0049),
    ):
        corners = [lid(-half_width, low, offset), lid(half_width, low, offset),
                   lid(half_width, high, offset), lid(-half_width, high, offset)]
        model.face(tuple(model.vertex(point) for point in corners), key,
                   ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)), smooth=False)


def main():
    recipes = (
        ("sofa", "Sofa", sofa, (2.08, 0.92, 0.88)),
        ("coffee_table", "Coffee Table", coffee_table, (0.97, 0.65, 0.42)),
        ("lounge_chair", "Lounge Chair", lounge_chair, (0.80, 0.82, 0.85)),
        ("floor_lamp", "Floor Lamp", floor_lamp, (0.46, 0.46, 1.55)),
        ("sideboard", "Sideboard", sideboard, (1.45, 0.42, 0.68)),
        ("rattan_chair", "Rattan Chair", rattan_chair, (0.65, 0.67, 0.84)),
        ("round_pouf", "Round Pouf", round_pouf, (0.52, 0.52, 0.40)),
        ("round_side_table", "Round Side Table", round_side_table, (0.50, 0.50, 0.52)),
        ("writing_desk", "Writing Desk", writing_desk, (1.27, 0.58, 0.76)),
        ("open_bookcase", "Open Bookcase", open_bookcase, (0.78, 0.32, 1.57)),
        ("single_bed", "Single Bed", single_bed, (1.02, 2.06, 0.90)),
        ("nightstand", "Nightstand", nightstand, (0.44, 0.39, 0.52)),
        ("ceramic_planter", "Ceramic Planter", ceramic_planter, (0.44, 0.43, 0.80)),
        ("wardrobe_carcass", "Wardrobe Carcass", wardrobe_carcass, (1.40, 0.56, 2.12)),
        ("wardrobe_panel", "Wardrobe Sliding Panel", wardrobe_panel, (0.704, 0.032, 1.98)),
        ("open_laptop", "Open Laptop", open_laptop, (0.32, 0.23, 0.20)),
    )
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=OUTPUT)
    names = tuple(recipe[0] for recipe in recipes)
    parser.add_argument("--assets", nargs="+", choices=names, help="GLB names without extensions (default: all)")
    arguments = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    selected = arguments.assets or names
    output = arguments.output_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    with TemporaryDirectory(prefix="spring_haven_furnishing_") as temporary:
        materials = surfaces(Path(temporary))
        for filename, label, build, dimensions in recipes:
            if filename not in selected:
                continue
            model = Model(materials)
            build(model)
            mesh = model.mesh(label, dimensions)
            obj = bpy.data.objects.new(label, mesh)
            bpy.context.scene.collection.objects.link(obj)
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            path = output / f"{filename}.glb"
            staging = Path(temporary) / path.name
            result = bpy.ops.export_scene.gltf(filepath=str(staging), export_format="GLB", use_selection=True,
                                               export_yup=True, export_image_format="AUTO", export_tangents=True)
            if result != {"FINISHED"}:
                raise RuntimeError(f"GLB export failed for {label}: {result}")
            path.write_bytes(staging.read_bytes())
            bpy.data.objects.remove(obj, do_unlink=True)
            bpy.data.meshes.remove(mesh)
            print(f"FURNISHING: {path.name} {path.stat().st_size / 1024:.0f} KiB", flush=True)


if __name__ == "__main__":
    main()
