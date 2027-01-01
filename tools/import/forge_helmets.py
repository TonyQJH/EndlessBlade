"""Build the mason, gate marshal and bell keeper's original glTF helmets.

Only Python 3 + numpy are needed. One mesh, four PBR materials and shared
vertices within each bevel. +Z is the visor, Y=0 the seat on the gorget.
No texture, downloaded geometry, GLB reader or proprietary DCC step.
"""
import json
import math
from pathlib import Path
import struct

import numpy as np


OUT = Path(__file__).resolve().parents[2] / "assets/models/forge"
TAU = math.tau


def unit(v):
    return v / np.maximum(1e-12, np.linalg.norm(v, axis=-1, keepdims=True))


class Forge:
    def __init__(self, colors):
        self.parts = [[] for _ in colors]
        self.materials = []
        for name, rgb, metal, rough in colors:
            self.materials.append(dict(name=name, pbrMetallicRoughness=dict(
                baseColorFactor=[*rgb, 1.0], metallicFactor=metal, roughnessFactor=rough)))

    def grid(self, mat, points, reverse=False):
        # Parametric strips: d(angle) cross d(height) points outwards.
        pos = np.asarray(points, float)
        dv, du = np.gradient(pos, axis=(0, 1))
        nor = unit(np.cross(du, dv))
        row, col = pos.shape[:2]
        i = np.arange(row * col).reshape(row, col)[:-1, :-1].ravel()
        triangles = np.stack((i, i + 1, i + col, i + 1, i + col + 1, i + col), -1).reshape(-1, 3)
        if reverse:
            nor = -nor
            triangles = triangles[:, ::-1]
        self.parts[mat].append((pos.reshape(-1, 3), nor.reshape(-1, 3), triangles))

    def shell(self, mat, rows, angle=math.pi, count=96, flutes=0.0):
        # Height, width, depth, backwards sweep, centreline pitch.
        points = []
        for height, radius, depth, sweep, tilt in rows:
            row = []
            for a in np.linspace(-angle, angle, count + 1):
                s, c = math.sin(a), math.cos(a)
                flute = 1 + flutes * math.cos(14 * a)
                row.append([radius * s * flute, height + tilt * max(0, c) ** 2, sweep + depth * c * flute])
            points.append(row)
        self.grid(mat, points)

    def bead(self, mat, start, end, radius, tip=None, n=12):
        a, b = np.array(start, float), np.array(end, float)
        axis = unit(b - a)
        local = np.eye(3)[np.argmin(np.abs(axis))]
        x = unit(np.cross(axis, local))
        y = np.cross(axis, x)
        ring = np.array([math.cos(t) * x + math.sin(t) * y for t in np.linspace(0, TAU, n + 1)])
        top = radius if tip is None else tip
        self.grid(mat, [a + ring * radius * 0.04, a + ring * radius,
                        a + (b - a) * 0.87 + ring * top, b + ring * top * 0.76, b + ring * top * 0.015])

    def write(self, name, height):
        packet = bytearray()
        doc = dict(asset={"version": "2.0", "generator": "EndlessBlade / foundry"},
                   scene=0, scenes=[{"nodes": [0]}], nodes=[dict(name=name, children=[1]), dict(name="Steel", mesh=0)],
                   materials=self.materials, bufferViews=[], accessors=[], meshes=[{"primitives": []}])

        def store(values, kind):
            start = len(packet)
            packet.extend(values.tobytes())
            packet.extend(b"\0" * (-len(packet) % 4))
            desc = dict(bufferView=len(doc["bufferViews"]), componentType=5123 if kind == "SCALAR" else 5126,
                        count=len(values), type=kind)
            if kind != "SCALAR":
                desc.update(min=values.min(axis=0).tolist(), max=values.max(axis=0).tolist())
            doc["bufferViews"].append(dict(buffer=0, byteOffset=start, byteLength=values.nbytes))
            doc["accessors"].append(desc)
            return len(doc["accessors"]) - 1

        total = 0
        for mat, parts in enumerate(self.parts):
            if not parts:
                continue
            xyz, normals, triangles = zip(*parts)
            vertices = (np.vstack(xyz) * height).astype("<f4")
            normal = np.vstack(normals).astype("<f4")
            if len(vertices) > 65535 or not np.all(np.linalg.norm(normal, axis=-1) > 0.999):
                raise ValueError(f"{name}: invalid surface {mat}")
            starts = np.cumsum([0] + [len(v) for v in xyz[:-1]])
            indices = np.vstack([t + offset for t, offset in zip(triangles, starts)]).astype("<u2")
            total += len(indices)
            doc["meshes"][0]["primitives"].append(dict(
                attributes=dict(POSITION=store(vertices, "VEC3"), NORMAL=store(normal, "VEC3")),
                indices=store(indices.ravel(), "SCALAR"), material=mat))
        doc["buffers"] = [dict(byteLength=len(packet))]
        header = json.dumps(doc, separators=(",", ":"), allow_nan=False).encode()
        header += b" " * (-len(header) % 4)
        data = struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(packet), len(header), b"JSON")
        data += header + struct.pack("<I4s", len(packet), b"BIN\0") + packet
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / (name + ".glb")).write_bytes(data)
        print(f"{name}: {total:,} triangles, {len(data):,} bytes")


def forge(name, height, metal, trim, jewel):
    king = name == "toll_crown"
    raven = name == "raven_mask"
    f = Forge([("Burnished iron", metal, .72, .39), ("Chased edge", trim, .80, .26),
               ("Vent", (.006, .008, .012), .35, .74), ("Enamel", jewel, .28, .19)])
    f.shell(0, [(.05, .225, .303, -.05, .01), (.08, .275, .327, -.047, .01),
                (.19, .308, .34, -.05, 0), (.50, .34, .398, -.047, 0),
                (.655, .344, .397, -.047, .018), (.72, .34, .39, -.043, 0),
                (.80, .31, .35, -.06, 0), (.88, .25, .285, -.073, 0),
                (.945, .166, .196, -.09, 0), (.98, .08, .11, -.10, 0),
                (1, .001, .003, -.115, 0)], flutes=.026 if king else .012)
    # Three lapped neck plates. Shorter on the breast, longer over
    # the back of the mail. Thin returns catch the light from behind.
    for i in range(3):
        h = i * .072
        radius = .326 + i * .006
        lip = -.065 + i * .007
        f.shell(0, [(h, radius, .415, lip, .076), (h + .017, radius + .004, .415, lip, .076),
                    (h + .096, radius - .021, .37, lip, .05)])
        f.shell(1, [(h, radius, .414, lip, .076), (h + .004, radius + .006, .417, lip, .076),
                    (h + .012, radius + .006, .417, lip, .075)])

    # The sight slit is a real recessed surface between the two plates.
    f.shell(2, [(.42, .354, .45, -.027, -.031), (.52, .354, .464, -.026, -.045),
                (.63, .353, .455, -.026, -.05)], 1.43)

    def face(level, arc, lift=0.0):
        c, s = math.cos(arc), math.sin(arc)
        keel = max(0, c) ** (8 if raven else 14)
        peak = .108 if raven else .064
        z = (.398 + level * .169 + lift) * c + keel * (peak + .038 * level)
        x = (.317 + .089 * level + lift) * s
        return np.array([x, level - (.062 if king else .048) * c ** 2, z - .041])

    def strip(mat, levels, arc, bump):
        f.grid(mat, [[face(h, a, off) for a in arc] for h, off in zip(levels, bump)])

    visor = np.linspace(-1.379, 1.379, 77)
    strip(0, [.095, .164, .365, .469, .526], visor, [-.046, .006, .003, .016, .012])
    strip(1, [.49, .505, .523, .53], visor, [.018, .03, .03, .004])
    strip(1, [.144, .160, .174], visor, [.001, .014, .005])
    strip(0, [.596, .641, .719], visor, [.011, .004, -.045])
    strip(1, [.595, .608, .631, .647], visor, [.010, .022, .024, -.003])
    strip(1, [.116, .206, .496, .602, .717], [-.063, 0, .063], [-.012, .022, .040, .039, -.012])
    f.shell(1, [(.68, .352, .404, -.051, .002), (.70, .362, .416, -.05, .012),
                (.73, .351, .407, -.045, .01)], flutes=.009)
    for sign in [-1, 1]:
        f.bead(1, (.325 * sign, .555, .068), (.387 * sign, .555, .068), .082, n=28)
        f.bead(0, (.385 * sign, .555, .068), (.403 * sign, .555, .068), .054, n=22)
        for i in range(6):
            a = sign * (.23 + i * .122)
            low, high = .228 + i * .014, .419 + i * .006
            strip(2, [low, low + .015, high - .012, high],
                  np.linspace(a - .036, a + .036, 4), [.013, .018, .021, .020])
            p = face(high + .039, a, .022)
            outward = unit(np.array([p[0], 0, p[2]]))
            f.bead(1, p - outward * .016, p + outward * .012, .010, n=8)
        a = sign * (.61 if king else .84)
        p = face(.698, a, -.013)
        f.bead(1, p, p + np.array([.11 * sign, .061, .027]), .029, .004)
        for i in range(4 if king else 3):
            root = np.array([sign * (.339 - .022 * i), .68 - .056 * i, -.058 - .07 * i])
            span = (.29 if king else .225 if raven else .12) - .016 * i
            high = (.405 if king else .212 if raven else .11) - .042 * i
            tip = root + np.array([sign * span, high, -.255])
            f.bead(1 if i % 2 == 0 else 0, root, tip, .058, .004)
    # Sun-dial brow and small cold-set stone.
    f.bead(1, (0, .644, .351), (0, .644, .535), .073 if king else .052, n=8)
    f.bead(3, (0, .644, .526), (0, .644, .557), .049 if king else .034, n=6)
    if king:
        for i in range(15):
            a = TAU * i / 15
            axis = np.array([math.sin(a), 0, math.cos(a)])
            foot = axis * .299 + [0, .707, -.041]
            peak = axis * .42 + [0, 1.15 - abs(math.sin(2.5 * a)) * .17, -.022]
            f.bead(1, foot, peak, .075, .004, n=6)
            f.bead(3, foot + axis * .054, foot + axis * .089, .032, n=8)
    else:
        f.bead(1, (0, .731, .324), (0, .965, .086), .018, .024)
        f.bead(1, (0, .963, .094), (0, 1.011, -.103), .025, .031)
        f.bead(1, (0, 1.011, -.103), (0, .976, -.24), .03, .017)
    f.write(name, height)


if __name__ == "__main__":
    forge("stone_sallet", .35, (.22, .27, .33), (.90, .64, .31), (.12, .84, 1.0))
    forge("toll_crown", .332, (.45, .22, .065), (1.0, .66, .23), (1.0, .13, .035))
    forge("raven_mask", .35, (.12, .14, .19), (.67, .70, .78), (.92, .08, .015))
