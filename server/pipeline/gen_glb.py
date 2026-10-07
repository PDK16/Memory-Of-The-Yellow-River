#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""GeoJSON -> GLB pipeline for the Yellow River digital twin scene.

Reads the real river LineString from rawfile/geo/yellow_river.geojson and the
35 site seed records from rawfile/sites_seed.json, then generates a GLB
containing:
  - a color-zoned terrain heightfield (valley / plain / loess hills / mountain)
  - bank + river water ribbons following the real GeoJSON polyline
  - one pillar mesh per era, colored to match the app-side eraColor palette

Pure standard library; no third-party dependencies.

Usage:
  python gen_glb.py                 # generate into server/pipeline/output/
  python gen_glb.py --install       # also copy into rawfile/scene/yellow_river.glb
  python gen_glb.py --cell 0.4      # finer terrain grid
"""

import argparse
import hashlib
import json
import math
import shutil
import struct
import sys
from datetime import datetime, timezone
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
RAWFILE = REPO / 'entry' / 'src' / 'main' / 'resources' / 'rawfile'
GEOJSON_PATH = RAWFILE / 'geo' / 'yellow_river.geojson'
SITES_PATH = RAWFILE / 'sites_seed.json'
DEFAULT_OUT_DIR = Path(__file__).resolve().parent / 'output'

# era -> (r, g, b) linear factors, mirroring Constants.ets eraColor()
ERA_COLORS = {
    '仰韶': (0.898, 0.243, 0.243),  # E53E3E
    '龙山': (0.867, 0.420, 0.125),  # DD6B20
    '夏商': (0.839, 0.620, 0.180),  # D69E2E
    '周':   (0.220, 0.631, 0.412),  # 38A169
    '汉唐': (0.194, 0.510, 0.808),  # 3182CE
    '宋':   (0.502, 0.353, 0.835),  # 805AD5
}
ERA_FALLBACK = (0.545, 0.361, 0.965)  # 8B5CF6

# terrain zone thresholds (by cell-center height) and colors
TERRAIN_ZONES = [
    (0.35, (0.659, 0.725, 0.541)),  # valley green   A8B98A
    (1.00, (0.788, 0.729, 0.561)),  # plain          C9BA8F
    (2.00, (0.690, 0.553, 0.341)),  # loess hills    B08D57
]
TERRAIN_MOUNTAIN = (0.490, 0.420, 0.365)  # 7D6B5D
BANK_COLOR = (0.851, 0.753, 0.541)  # D9C08A
RIVER_COLOR = (0.180, 0.435, 0.718)  # 2E6FB7


def clamp(v, lo, hi):
    return lo if v < lo else (hi if v > hi else v)


# --------------------------------------------------------------------------
# data loading
# --------------------------------------------------------------------------

def load_river_lines(path):
    with open(path, encoding='utf-8') as f:
        gj = json.load(f)
    lines = []
    for ft in gj.get('features', []):
        geom = ft.get('geometry') or {}
        gtype = geom.get('type')
        coords = geom.get('coordinates')
        if gtype == 'LineString' and isinstance(coords, list):
            lines.append([(float(p[0]), float(p[1])) for p in coords])
        elif gtype == 'MultiLineString' and isinstance(coords, list):
            for part in coords:
                lines.append([(float(p[0]), float(p[1])) for p in part])
    return lines


def load_sites(path):
    with open(path, encoding='utf-8') as f:
        raw = json.load(f)
    sites = []
    for s in raw:
        try:
            lng = float(s['lng'])
            lat = float(s['lat'])
        except (KeyError, TypeError, ValueError):
            continue
        if abs(lng) > 180 or abs(lat) > 90:
            continue
        sites.append({
            'name': str(s.get('name', '')),
            'era': str(s.get('era', '')),
            'lng': lng,
            'lat': lat,
        })
    return sites


# --------------------------------------------------------------------------
# projection
# --------------------------------------------------------------------------

class Projection:
    """Equirectangular lng/lat -> local plane (x, z), z grows southward."""

    def __init__(self, min_lng, max_lng, min_lat, max_lat,
                 units_per_deg=10.0, margin=4.0):
        self.cx = (min_lng + max_lng) / 2.0
        self.cy = (min_lat + max_lat) / 2.0
        self.sx = units_per_deg
        self.sy = units_per_deg * math.cos(math.radians(self.cy))
        half_w = (max_lng - min_lng) / 2.0 * self.sx + margin
        half_h = (max_lat - min_lat) / 2.0 * self.sy + margin
        self.half_w = half_w
        self.half_h = half_h

    def to_world(self, lng, lat):
        return ((lng - self.cx) * self.sx, (self.cy - lat) * self.sy)


# --------------------------------------------------------------------------
# terrain height (procedural, geo-informed; DEM can be plugged in later)
# --------------------------------------------------------------------------

def dist_to_seg(px, pz, ax, az, bx, bz):
    abx, abz = bx - ax, bz - az
    apx, apz = px - ax, pz - az
    denom = abx * abx + abz * abz
    if denom < 1e-12:
        return math.hypot(apx, apz)
    t = clamp((apx * abx + apz * abz) / denom, 0.0, 1.0)
    return math.hypot(px - (ax + t * abx), pz - (az + t * abz))


class RiverField:
    def __init__(self, world_lines):
        self.segs = []
        for line in world_lines:
            for i in range(len(line) - 1):
                self.segs.append((line[i][0], line[i][1],
                                  line[i + 1][0], line[i + 1][1]))

    def dist(self, x, z):
        best = 1e18
        for ax, az, bx, bz in self.segs:
            d = dist_to_seg(x, z, ax, az, bx, bz)
            if d < best:
                best = d
        return best


def terrain_height(x, z, river_dist):
    """Loess-plateau-inspired procedural relief, flattened near the river.

    A real DEM provider can replace this function later without touching the
    mesh assembly code below.
    """
    f = clamp((river_dist - 2.0) / 7.0, 0.0, 1.0)
    h = (1.6 * math.sin(x * 0.18 + 1.2) * math.cos(z * 0.23)
         + 0.9 * math.sin((x + z) * 0.13 + 0.5))
    if x < -12.0:
        h += (-12.0 - x) * 0.16   # west loess tableland uplift
    if z > 8.0:
        h += (z - 8.0) * 0.22     # south Funiu mountains
    if x > 20.0:
        h += (x - 20.0) * 0.10    # east Taihang edge
    if h < 0.0:
        h = 0.0
    return h * f


# --------------------------------------------------------------------------
# GLB assembly
# --------------------------------------------------------------------------

GL_FLOAT = 5126
GL_USHORT = 5123
TARGET_ARRAY = 34962
TARGET_ELEMENT = 34963


class GlbBuilder:
    def __init__(self):
        self.bin = bytearray()
        self.buffer_views = []
        self.accessors = []
        self.meshes = []
        self.materials = []
        self.nodes = []
        self.triangles = 0

    def _append(self, data, target):
        while len(self.bin) % 4:
            self.bin.append(0)
        offset = len(self.bin)
        self.bin.extend(data)
        self.buffer_views.append({
            'buffer': 0,
            'byteOffset': offset,
            'byteLength': len(data),
            'target': target,
        })
        return len(self.buffer_views) - 1

    def add_positions(self, pos):
        data = struct.pack('<%df' % len(pos), *pos)
        view = self._append(data, TARGET_ARRAY)
        xs = pos[0::3]
        ys = pos[1::3]
        zs = pos[2::3]
        self.accessors.append({
            'bufferView': view,
            'componentType': GL_FLOAT,
            'count': len(pos) // 3,
            'type': 'VEC3',
            'min': [min(xs), min(ys), min(zs)],
            'max': [max(xs), max(ys), max(zs)],
        })
        return len(self.accessors) - 1

    def add_normals(self, nrm):
        data = struct.pack('<%df' % len(nrm), *nrm)
        view = self._append(data, TARGET_ARRAY)
        self.accessors.append({
            'bufferView': view,
            'componentType': GL_FLOAT,
            'count': len(nrm) // 3,
            'type': 'VEC3',
        })
        return len(self.accessors) - 1

    def add_indices(self, idx):
        data = struct.pack('<%dH' % len(idx), *idx)
        view = self._append(data, TARGET_ELEMENT)
        self.accessors.append({
            'bufferView': view,
            'componentType': GL_USHORT,
            'count': len(idx),
            'type': 'SCALAR',
            'min': [min(idx)],
            'max': [max(idx)],
        })
        return len(self.accessors) - 1

    def add_material(self, rgb, roughness=0.9):
        self.materials.append({
            'pbrMetallicRoughness': {
                'baseColorFactor': [rgb[0], rgb[1], rgb[2], 1.0],
                'metallicFactor': 0.0,
                'roughnessFactor': roughness,
            },
        })
        return len(self.materials) - 1

    def add_mesh(self, pos_acc, nrm_acc, idx_acc, mat_idx):
        self.meshes.append({
            'primitives': [{
                'attributes': {'POSITION': pos_acc, 'NORMAL': nrm_acc},
                'indices': idx_acc,
                'material': mat_idx,
            }],
        })
        self.nodes.append({'mesh': len(self.meshes) - 1})

    def build(self, generator_name):
        node_ids = list(range(len(self.nodes)))
        doc = {
            'asset': {'version': '2.0', 'generator': generator_name},
            'scene': 0,
            'scenes': [{'nodes': node_ids}],
            'nodes': self.nodes,
            'meshes': self.meshes,
            'materials': self.materials,
            'accessors': self.accessors,
            'bufferViews': self.buffer_views,
            'buffers': [{'byteLength': len(self.bin)}],
        }
        json_bytes = json.dumps(doc, separators=(',', ':')).encode('utf-8')
        json_pad = (4 - len(json_bytes) % 4) % 4
        json_bytes += b' ' * json_pad
        bin_pad = (4 - len(self.bin) % 4) % 4
        bin_data = bytes(self.bin) + b'\x00' * bin_pad
        total = 12 + 8 + len(json_bytes) + 8 + len(bin_data)
        out = bytearray()
        out += struct.pack('<III', 0x46546C67, 2, total)
        out += struct.pack('<II', len(json_bytes), 0x4E4F534A)
        out += json_bytes
        out += struct.pack('<II', len(bin_data), 0x004E4942)
        out += bin_data
        return bytes(out)


# --------------------------------------------------------------------------
# mesh construction
# --------------------------------------------------------------------------

def build_terrain(glb, proj, river, cell):
    cols = int(math.ceil(proj.half_w * 2.0 / cell)) + 1
    rows = int(math.ceil(proj.half_h * 2.0 / cell)) + 1
    pos = []
    nrm = []
    heights = []
    for r in range(rows):
        z = -proj.half_h + r * cell
        for c in range(cols):
            x = -proj.half_w + c * cell
            h = terrain_height(x, z, river.dist(x, z))
            heights.append(h)
            pos.extend((x, h, z))
    # smooth normals via central differences on the heightfield
    for r in range(rows):
        for c in range(cols):
            hl = heights[r * cols + max(c - 1, 0)]
            hr = heights[r * cols + min(c + 1, cols - 1)]
            hu = heights[max(r - 1, 0) * cols + c]
            hd = heights[min(r + 1, rows - 1) * cols + c]
            dx = (hr - hl) / (2.0 * cell)
            dz = (hd - hu) / (2.0 * cell)
            n = math.sqrt(dx * dx + 1.0 + dz * dz)
            nrm.extend((-dx / n, 1.0 / n, -dz / n))
    pos_acc = glb.add_positions(pos)
    nrm_acc = glb.add_normals(nrm)

    # bucket each cell into a terrain zone by its center height
    zone_colors = [z[1] for z in TERRAIN_ZONES] + [TERRAIN_MOUNTAIN]
    zone_idx = [[] for _ in zone_colors]
    for r in range(rows - 1):
        for c in range(cols - 1):
            a = r * cols + c
            b = a + 1
            cc = (r + 1) * cols + c
            d = cc + 1
            hc = (heights[a] + heights[b] + heights[cc] + heights[d]) / 4.0
            zone = len(TERRAIN_ZONES)
            for i, (thr, _) in enumerate(TERRAIN_ZONES):
                if hc < thr:
                    zone = i
                    break
            zone_idx[zone].extend((a, b, d, a, d, cc))
    used_zones = 0
    for zi, idx in enumerate(zone_idx):
        if not idx:
            continue
        mat = glb.add_material(zone_colors[zi])
        idx_acc = glb.add_indices(idx)
        glb.add_mesh(pos_acc, nrm_acc, idx_acc, mat)
        glb.triangles += len(idx) // 3
        used_zones += 1
    return used_zones, cols * rows


def build_ribbon(glb, world_line, half_w, y, color, roughness):
    n = len(world_line)
    pos = []
    for i, (x, z) in enumerate(world_line):
        if i < n - 1:
            dx, dz = world_line[i + 1][0] - x, world_line[i + 1][1] - z
        else:
            dx, dz = x - world_line[i - 1][0], z - world_line[i - 1][1]
        length = math.hypot(dx, dz) or 1.0
        px, pz = -dz / length * half_w, dx / length * half_w
        pos.extend((x + px, y, z + pz, x - px, y, z - pz))
    nrm = [0.0, 1.0, 0.0] * (n * 2)
    idx = []
    for i in range(n - 1):
        a, b = i * 2, i * 2 + 1
        c2, d2 = (i + 1) * 2, (i + 1) * 2 + 1
        idx.extend((a, c2, b, b, c2, d2))
    pos_acc = glb.add_positions(pos)
    nrm_acc = glb.add_normals(nrm)
    idx_acc = glb.add_indices(idx)
    mat = glb.add_material(color, roughness)
    glb.add_mesh(pos_acc, nrm_acc, idx_acc, mat)
    glb.triangles += len(idx) // 3


def build_pillars(glb, proj, river, sites):
    by_era = {}
    for s in sites:
        by_era.setdefault(s['era'], []).append(s)
    built = 0
    for era, group in sorted(by_era.items()):
        pos = []
        nrm = []
        idx = []
        base = 0
        for s in group:
            x, z = proj.to_world(s['lng'], s['lat'])
            h0 = terrain_height(x, z, river.dist(x, z))
            top = h0 + 1.6
            hb, ht = 0.36, 0.22
            corners = [(-hb, -hb), (hb, -hb), (hb, hb), (-hb, hb)]
            for j, (ox, oz) in enumerate(corners):
                length = math.hypot(ox, oz) or 1.0
                nx, nz = ox / length, oz / length
                pos.extend((x + ox, h0, z + oz))
                nrm.extend((nx, 0.0, nz))
            for j, (ox, oz) in enumerate(corners):
                length = math.hypot(ox, oz) or 1.0
                nx, nz = ox / length, oz / length
                pos.extend((x + ox, top, z + oz))
                nrm.extend((nx, 0.0, nz))
            b0, b1, b2, b3 = base, base + 1, base + 2, base + 3
            t0, t1, t2, t3 = base + 4, base + 5, base + 6, base + 7
            idx.extend((
                b0, b1, t1, b0, t1, t0,
                b1, b2, t2, b1, t2, t1,
                b2, b3, t3, b2, t3, t2,
                b3, b0, t0, b3, t0, t3,
                t0, t1, t2, t0, t2, t3,
            ))
            base += 8
        pos_acc = glb.add_positions(pos)
        nrm_acc = glb.add_normals(nrm)
        idx_acc = glb.add_indices(idx)
        color = ERA_COLORS.get(era, ERA_FALLBACK)
        mat = glb.add_material(color, 0.8)
        glb.add_mesh(pos_acc, nrm_acc, idx_acc, mat)
        glb.triangles += len(idx) // 3
        built += 1
    return built


# --------------------------------------------------------------------------
# main
# --------------------------------------------------------------------------

def smooth_line(line, passes=2):
    """Chaikin corner-cutting to make the 16-point polyline look natural."""
    for _ in range(passes):
        out = [line[0]]
        for i in range(len(line) - 1):
            ax, az = line[i]
            bx, bz = line[i + 1]
            out.append((ax * 0.75 + bx * 0.25, az * 0.75 + bz * 0.25))
            out.append((ax * 0.25 + bx * 0.75, az * 0.25 + bz * 0.75))
        out.append(line[-1])
        line = out
    return line


def verify_glb(path):
    data = path.read_bytes()
    magic, version, length = struct.unpack_from('<III', data, 0)
    if magic != 0x46546C67 or version != 2 or length != len(data):
        raise RuntimeError('GLB header verification failed')
    json_len, json_type = struct.unpack_from('<II', data, 12)
    if json_type != 0x4E4F534A:
        raise RuntimeError('GLB JSON chunk marker mismatch')
    doc = json.loads(data[20:20 + json_len].decode('utf-8'))
    for acc in doc['accessors']:
        view = doc['bufferViews'][acc['bufferView']]
        if view['byteOffset'] + view['byteLength'] > doc['buffers'][0]['byteLength']:
            raise RuntimeError('bufferView out of range: %d' % acc['bufferView'])
    return len(doc['meshes']), len(doc['materials'])


def main():
    ap = argparse.ArgumentParser(description='Generate Yellow River twin GLB')
    ap.add_argument('--cell', type=float, default=0.6,
                    help='terrain grid cell size in world units')
    ap.add_argument('--out-dir', type=Path, default=DEFAULT_OUT_DIR)
    ap.add_argument('--install', action='store_true',
                    help='also copy the GLB into rawfile/scene/')
    args = ap.parse_args()

    river_lines = load_river_lines(GEOJSON_PATH)
    sites = load_sites(SITES_PATH)
    if not river_lines or not sites:
        print('ERROR: empty river geojson or sites seed', file=sys.stderr)
        return 1

    lngs = [p[0] for line in river_lines for p in line] + [s['lng'] for s in sites]
    lats = [p[1] for line in river_lines for p in line] + [s['lat'] for s in sites]
    proj = Projection(min(lngs), max(lngs), min(lats), max(lats))
    world_lines = [[proj.to_world(lng, lat) for lng, lat in line]
                   for line in river_lines]
    river = RiverField(world_lines)

    glb = GlbBuilder()
    zones, vert_count = build_terrain(glb, proj, river, args.cell)
    for line in world_lines:
        smooth = smooth_line(line)
        build_ribbon(glb, smooth, 1.7, 0.04, BANK_COLOR, 0.95)
        build_ribbon(glb, smooth, 0.85, 0.10, RIVER_COLOR, 0.3)
    era_meshes = build_pillars(glb, proj, river, sites)
    blob = glb.build('hhjy-glb-pipeline v3')

    args.out_dir.mkdir(parents=True, exist_ok=True)
    out_path = args.out_dir / 'yellow_river_v3.glb'
    out_path.write_bytes(blob)
    meshes, materials = verify_glb(out_path)

    manifest = {
        'version': 3,
        'generated_at': datetime.now(timezone.utc).isoformat(),
        'file': out_path.name,
        'size_bytes': len(blob),
        'md5': hashlib.md5(blob).hexdigest(),
        'triangles': glb.triangles,
        'meshes': meshes,
        'materials': materials,
        'terrain_vertices': vert_count,
        'terrain_zones': zones,
        'era_pillar_meshes': era_meshes,
        'source': {
            'geojson': 'rawfile/geo/yellow_river.geojson',
            'sites': 'rawfile/sites_seed.json',
            'sites_count': len(sites),
        },
    }
    (args.out_dir / 'manifest.json').write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')

    print('GLB written: %s (%d bytes, %.1f KB)' % (out_path, len(blob), len(blob) / 1024))
    print('triangles=%d meshes=%d materials=%d terrain_verts=%d zones=%d era_meshes=%d'
          % (glb.triangles, meshes, materials, vert_count, zones, era_meshes))

    if args.install:
        dest = RAWFILE / 'scene' / 'yellow_river.glb'
        shutil.copyfile(out_path, dest)
        print('installed to %s' % dest)
    return 0


if __name__ == '__main__':
    sys.exit(main())
