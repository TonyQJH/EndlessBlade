"""Prepare the second CC0 gear batch from named source GLBs, offline.

Usage: python3 tools/import/prepare_gear.py /path/to/downloads
See assets/ASSETS_CREDITS.md for sources. Only the listed single-mesh exports
are supported. No runtime Python or third-party Godot plugin is required.
"""
import io
import json
from pathlib import Path
import struct
import sys

from PIL import Image, ImageChops, ImageOps


ROOT = Path(__file__).resolve().parents[2] / "assets/models/cc0"
MODELS = {
    "weapons": [
        "absolute-shadow-sword", "exile-sword", "holy-war-halberd", "medieval-longsword",
        "viking-sword-helicoidal", "cutlass", "rapier", "scythe", "trident", "war-hammer",
        "buckler", "tower-shield", "kite-shield", "round-wood-iron-bound-shield",
    ],
    "helmets": ["great-helm", "knight-helmet", "knight-visored-helmet", "viking-helmet"],
}
# Triangle counts and half-open ranges of entire separate components. Remove
# the display stand, narrow decorative knuckle bows incompatible with the
# gauntlet, and fixed grip bars replaced by the fitted in-game shield bails.
REMOVE = {
    "cutlass": (9592, [(6232, 8392), (8560, 9592)]),
    "rapier": (9788, [(4040, 4712), (5672, 6032)]),
    "tower-shield": (14104, [(12760, 13516)]),
    "buckler": (13920, [(12120, 13920)]),
}


def chunk(kind, data, padding):
    data += padding * (-len(data) % 4)
    return struct.pack("<I4s", len(data), kind) + data


def weather(image, name):
    """Bring the bright, clean prop kit closer to the existing worn metalwork."""
    rgb = image.convert("RGB")
    red, green, blue = rgb.split()
    light = ImageOps.grayscale(rgb)
    steel = ImageOps.colorize(light, "#12151b", "#bec9d3", "#414a57", midpoint=150)
    brass = ImageOps.colorize(light, "#1d1411", "#e1ba76", "#6c4b2d", midpoint=155)
    warm = ImageChops.subtract(red, blue, scale=0.26)
    result = Image.composite(brass, steel, warm)
    if name == "tower-shield":
        wood = ImageOps.colorize(light, "#110e0b", "#a97b4b", "#453124", midpoint=162)
        result = Image.composite(wood, result, ImageChops.subtract(red, green, scale=0.16))
    elif name == "kite-shield":
        enamel = ImageOps.colorize(light, "#06090c", "#568292", "#182b47", midpoint=164)
        result = Image.composite(enamel, result, ImageChops.subtract(blue, red, scale=0.30))
    elif name == "knight-helmet":
        plume = ImageOps.colorize(light, "#110608", "#c64431", "#661812")
        result = Image.composite(plume, result, ImageChops.subtract(red, green, scale=0.35))
    # Reuse the castle's actual CC0 pitting rather than adding a runtime pass.
    with Image.open(ROOT.parents[1] / "textures/cc0/metal_plate_02_diff.jpg") as metal:
        wear = ImageOps.autocontrast(metal.convert("L").resize(image.size), cutoff=1)
    return ImageChops.multiply(result, wear.point(lambda v: 143 + 0.44 * v).convert("RGB"))


def prepare(path):
    data = path.read_bytes()
    magic, version, size, header, kind = struct.unpack_from("<4sIII4s", data)
    if (magic, version, size, kind) != (b"glTF", 2, len(data), b"JSON"):
        raise ValueError(f"Invalid GLB: {path}")
    doc = json.loads(data[20:20 + header])
    binary = data[28 + header:]
    if len(doc["buffers"]) != 1 or any("uri" in v for v in doc["buffers"] + doc["images"]):
        raise ValueError(f"Expected embedded data: {path}")
    views = doc["bufferViews"]
    parts = [binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in views]
    if path.stem in REMOVE:
        triangles, ranges = REMOVE[path.stem]
        primitive, = doc["meshes"][0]["primitives"]
        index = doc["accessors"][primitive["indices"]]
        part = index["bufferView"]
        if (index["count"], index["componentType"], len(parts[part])) != (triangles * 3, 5123, triangles * 6):
            raise ValueError(f"Mesh topology changed: {path}")
        for first, end in reversed(ranges):
            parts[part] = parts[part][:first * 6] + parts[part][end * 6:]
        index["count"] = len(parts[part]) // 2
        index.pop("min", None)
        index.pop("max", None)

    for texture in doc["images"]:
        part = texture["bufferView"]
        with Image.open(io.BytesIO(parts[part])) as image:
            if max(image.size) <= 512:
                continue
            fmt = image.format
            image.thumbnail((512, 512), Image.Resampling.LANCZOS)
            if texture.get("name", "").endswith("_body_basecolor"):
                image = weather(image, path.stem)
            output = io.BytesIO()
            image.save(output, fmt, quality=95, subsampling=0)
            parts[part] = output.getvalue()

    packed = bytearray()
    for view, payload in zip(views, parts):
        packed.extend(b"\0" * (-len(packed) % 4))
        view.update(byteOffset=len(packed), byteLength=len(payload))
        packed.extend(payload)
    doc["buffers"][0]["byteLength"] = len(packed)
    payload = chunk(b"JSON", json.dumps(doc, separators=(",", ":")).encode(), b" ")
    payload += chunk(b"BIN\0", bytes(packed), b"\0")
    return struct.pack("<4sII", magic, version, 12 + len(payload)) + payload


def main(source):
    for folder, names in MODELS.items():
        for name in names:
            dest = ROOT / folder / (name.replace("-", "_") + ".glb")
            dest.write_bytes(prepare(source / (name + ".glb")))
            # Let Godot populate the UID and import defaults on first import.
            # Keep the maps embedded instead of checking in a second texture set.
            sidecar = dest.with_suffix(".glb.import")
            if not sidecar.exists():
                settings = '[remap]\n\nimporter="scene"\n\n[params]\n\ngltf/embedded_image_handling=2\n'
                if name == "holy-war-halberd":
                    settings += 'import_script/path="res://tools/import/fit_gear.gd"\n'
                sidecar.write_text(settings)
            print(dest.name, dest.stat().st_size)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
