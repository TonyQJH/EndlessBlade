"""Bake the CC0 Knight and in-place locomotion clips into a Godot AnimationLibrary.

python3 tools/import/prepare_motion.py [--knight /path/to/Knight.glb] [--check]
Requires numpy and scipy. Without --knight, gh fetches just the pinned Git blob.
See assets/motion/SOURCES.md for the files, license and retargeting conventions.
"""

import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess

import numpy as np
from scipy.spatial.transform import Rotation, Slerp


ASSETS = Path(__file__).resolve().parents[2] / "assets"
KNIGHT = "repos/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0/git/blobs/717b56ca2b5ff5392679774725201ba03a3eefab"
CHECKSUMS = {
    "Knight.glb": "60428e3abc09ba83e595d256e3af8c5c976b46cdae599f0802fc82b4a3445168",
    "anim_walk.glb": "45dc7291aa8ffcd9819961d0bf551b2712ff4aa3ada61c09e91a7668b85d4f67",
    "anim_run.glb": "d38ddfa00c9d1e90f33c6ae07734ca65244868a1a617bfaccc8d1ccc85423be5",
}
# Source frames at 30 Hz: end of draw, edge through the standing line, end of
# follow-through. These are animation landmarks, NOT gameplay frame counts.
ATTACKS = {
    "1H_Melee_Attack_Slice_Horizontal": (6, 8, 13),
    "1H_Melee_Attack_Slice_Diagonal": (10, 12, 15),
    "1H_Melee_Attack_Chop": (15, 18, 21),
    "1H_Melee_Attack_Stab": (10, 14, 19),
    "2H_Melee_Attack_Slice": (10, 13, 20),
    "2H_Melee_Attack_Chop": (18, 25, 29),
    "2H_Melee_Attack_Stab": (10, 14, 19),
    "Dualwield_Melee_Attack_Slice": (15, 19, 25),
    "Dualwield_Melee_Attack_Chop": (12, 15, 20),
    "Block_Attack": (8, 14, 19),
}
REACTIONS = ["Block", "Block_Hit", "Hit_A", "Hit_B", "Dodge_Left", "Dodge_Right"]


class GLB:
    """Only the float TRS channels of these three verified GLBs are needed."""

    def __init__(self, name, data):
        if hashlib.sha256(data).hexdigest() != CHECKSUMS[name]:
            raise ValueError(f"{name}: unexpected source; see assets/motion/SOURCES.md")
        size = struct.unpack_from("<I", data, 12)[0]
        self.doc = json.loads(data[20:20 + size])
        self.buffer = memoryview(data)[28 + size:]
        self.nodes = self.doc["nodes"]
        self.parents = {i: j for j, node in enumerate(self.nodes) for i in node.get("children", [])}

    def floats(self, index):
        a = self.doc["accessors"][index]
        view = self.doc["bufferViews"][a["bufferView"]]
        assert a["componentType"] == 5126
        width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.ndarray((a["count"], width), "<f4", self.buffer,
                          view.get("byteOffset", 0) + a.get("byteOffset", 0),
                          (view.get("byteStride", 4 * width), 4)).astype(float)

    def sample(self, name):
        clip = next(a for a in self.doc["animations"] if a["name"] == name)
        channels = {(c["target"]["node"], c["target"]["path"]): clip["samplers"][c["sampler"]]
                    for c in clip["channels"]}
        times = np.unique(np.concatenate([self.floats(s["input"])[:, 0] for s in clip["samplers"]]))
        assert np.allclose(np.diff(times), 1 / 30)
        cache = {}

        def channel(i, path, rest):
            s = channels.get((i, path))
            if not s:
                return np.tile(self.nodes[i].get(path, rest), (len(times), 1))
            assert s.get("interpolation", "LINEAR") == "LINEAR"
            t = self.floats(s["input"])[:, 0]
            v = self.floats(s["output"])
            if np.array_equal(t, times):
                return v
            if path == "rotation" and len(t) > 1:
                return Slerp(t, Rotation.from_quat(v))(times.clip(t[0], t[-1])).as_quat()
            return np.column_stack([np.interp(times, t, col) for col in v.T])

        def world(i):
            if i not in cache:
                m = np.tile(np.eye(4), (len(times), 1, 1))
                rotation = Rotation.from_quat(channel(i, "rotation", (0, 0, 0, 1)))
                m[:, :3, :3] = rotation.as_matrix() * channel(i, "scale", (1, 1, 1))[:, None, :]
                m[:, :3, 3] = channel(i, "translation", (0, 0, 0))
                cache[i] = world(self.parents[i]) @ m if i in self.parents else m
            return cache[i]

        return {n["name"]: world(i) for i, n in enumerate(self.nodes) if "name" in n}


def length(v):
    return np.linalg.norm(v, axis=1, keepdims=True)


def unit(v):
    return v / length(v)


def tilt(axis):
    # Pitch of +Z towards -Y, measured independently of the bone's rest axes.
    return np.arctan2(-axis[:, 1], axis[:, 2])


def tracks(d, gait=False):
    def point(kay, human):
        return d[human if gait else kay][:, :3, 3]

    hips = point("hips", "Hips")
    left = point("upperarm.l", "LeftArm")
    right = point("upperarm.r", "RightArm")
    shoulders = unit(left - right)
    belt = unit(point("upperleg.l", "LeftUpLeg") - point("upperleg.r", "RightUpLeg"))
    back = unit(0.5 * (left + right) - hips)
    trunk = np.column_stack((np.arctan2(back[:, 2], back[:, 1]),
                             np.arctan2(-shoulders[:, 2], shoulders[:, 0]),
                             np.arcsin(shoulders[:, 1])))
    pelvis = np.column_stack((np.arcsin(belt[:, 1]), np.arctan2(-belt[:, 2], belt[:, 0]),
                              np.arctan2(-back[:, 0], back[:, 1])))
    if gait:
        out = {"Root": hips - hips[:-1].mean(axis=0), "Trunk": trunk, "Belt": pelvis}
    else:
        out = {"Root": hips - hips[0], "Trunk": trunk - trunk[0], "Belt": pelvis - pelvis[0]}
    for side, key, shoulder in (("Right", ".r", right), ("Left", ".l", left)):
        elbow = point("lowerarm" + key, side + "ForeArm")
        wrist = point("wrist" + key, side + "Hand")
        out[side + "Arm"] = unit(elbow - shoulder)
        out[side + "Fore"] = unit(wrist - elbow)
        if gait:
            thigh = point("", side + "UpLeg")
            knee = point("", side + "Leg")
            ankle = point("", side + "Foot")
            toe = point("", side + "ToeBase")
            leg = length(knee - thigh) + length(ankle - knee)
            shoe = (ankle - thigh) / leg
            shoe[:, 1] = ((ankle[:, 1] - ankle[:, 1].min()) / leg[:, 0]).clip(min=0)
            out[side + "Foot"] = shoe
            flat = np.argmin(ankle[:, 1])
            roll = np.unwrap(tilt(toe - ankle))
            out[side + "Roll"] = np.column_stack((roll - roll[flat], unit(knee - thigh)[:, [0, 2]]))
        else:
            slot = d["handslot" + key]
            grip = slot[:, :3, 3]
            # Normalize reach per source limb. The destination may be a short
            # human or a giant; do not copy translations between skeletons.
            arm = length(elbow - shoulder) + length(wrist - elbow) + length(grip - wrist)
            out[side + "Grip"] = (grip - shoulder) / arm
            out[side + "Edge"] = unit(slot[:, :3, 1])
    return out


def number(x):
    return f"{float(x):.6f}".rstrip("0").rstrip(".") if abs(x) >= 0.0000005 else "0"


def library(clips):
    lines = [f'[gd_resource type="AnimationLibrary" load_steps={len(clips) + 1} format=3]',
             "; Generated by tools/import/prepare_motion.py. CC0 sources: assets/motion/SOURCES.md."]
    ids = []
    for name, vectors in clips.items():
        count = len(vectors["Root"])
        sub = f"Animation_{len(ids) + 1}"
        ids.append(f'&"{name}": SubResource("{sub}")')
        lines.extend(("", f'[sub_resource type="Animation" id="{sub}"]',
                      f'resource_name = "{name}"', f"length = {number((count - 1) / 30)}", "step = 0.03333333"))
        if name in ATTACKS:
            marks = ", ".join(number(i / 30) for i in ATTACKS[name])
            lines.append(f"metadata/beats = Vector3({marks})")
        if name.startswith("Armature|"):
            lines.append("loop_mode = 1")
        for index, (path, values) in enumerate(vectors.items()):
            assert values.shape == (count, 3) and np.isfinite(values).all()
            track = f"tracks/{index}/"
            # Godot native position tracks are compact Vector3 samplers. These
            # paths name semantic channels, not nodes in a particular model.
            keys = ", ".join(f"{number(i / 30)}, 1, " + ", ".join(map(number, v))
                             for i, v in enumerate(values))
            lines.extend((track + 'type = "position_3d"', track + f'path = NodePath("{path}")',
                          track + "interp = 2", track + "loop_wrap = false",
                          track + f"keys = PackedFloat32Array({keys})"))
    lines.extend(("", "[resource]", "_data = {", ",\n".join(ids), "}", ""))
    return "\n".join(lines).encode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--knight", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = args.knight.read_bytes() if args.knight else subprocess.check_output(
        ["gh", "api", "-H", "Accept: application/vnd.github.raw+json", KNIGHT])
    source = GLB("Knight.glb", data)
    clips = {name: tracks(source.sample(name)) for name in [*ATTACKS, *REACTIONS]}
    for file in ("anim_walk.glb", "anim_run.glb"):
        source = GLB(file, (ASSETS / "models/cc0/characters" / file).read_bytes())
        name = source.doc["animations"][0]["name"]
        clips[name] = tracks(source.sample(name), gait=True)
    packed = library(clips)
    target = ASSETS / "motion/fighter.tres"
    if args.check:
        if target.read_bytes() != packed:
            raise SystemExit("fighter.tres is stale; rerun without --check")
    else:
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(packed)
    print(f"{target.name}: {len(clips)} clips, {sum(map(len, clips.values()))} tracks, "
          f"{len(packed)} bytes, sha256={hashlib.sha256(packed).hexdigest()}")


if __name__ == "__main__":
    main()
