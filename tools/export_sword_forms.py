"""Package the nine touch replays from tests/render_sword_forms.gd."""

import re

from PIL import Image

from replay_media import FPS, capture_args, movie, pairs


SCHOOLS = {
    "inferno": ("炼狱圣骑", "右下斩击", "#ffa778"),
    "frost": ("极冰圣骑", "向下斩击", "#84e6ff"),
    "storm": ("雷霆圣骑", "向左斩击", "#ffdb70"),
    "venom": ("剧毒圣骑", "右上斩击", "#a7ec85"),
}
ENDINGS = {"quick": "opening", "hammer": "opening", "joint": "spot", "ice": "rune", "venin": "opening"}


def stills(source, dest, cues):
    shots = []
    for key, (name, direction, color) in SCHOOLS.items():
        ticks = cues[key + "-guard1"] - cues[key + "-open1"]
        shots.append((key + "-tell1", f"{name}   ·   {direction}", f"首击 {ticks / FPS:.3f} 秒", color))
    pairs(source, dest / "sword-forms.webp", shots)
    pairs(source, dest / "finish-beats.webp", [
        ("quick-contact", "霜王长剑", "向右斩击", "#84e6ff"),
        ("hammer-contact", "毁灭重锤", "向右斩击", "#ffa778"),
        ("joint-spot", "闪后突刺", "闪避成功", "#91d4ff"),
        ("joint-contact", "巨灵锈剑", "突刺命中", "#ffdb70"),
        ("ice-recoil", "寒冰", "法术命中", "#84e6ff"),
        ("venin-contact", "剧毒镰刃", "持续伤害", "#a7ec85"),
    ])
    with Image.open(source / "inferno-kit.png") as frame:
        frame.save(dest / "counter-loadout.webp", quality=95, method=6)


def scenes(cues):
    # Preserve the entire three-hit guard. For the other five duels,
    # keep one second of lead-in to the opportunity, not just the kill.
    cuts = []
    elapsed = 0
    for key in [*SCHOOLS, *ENDINGS]:
        start = cues[key + "-start"]
        if key in ENDINGS:
            start = max(start, cues[f"{key}-{ENDINGS[key]}"] - FPS)
        contact = cues[key + "-contact"]
        end = cues[key + "-ground"] + 1
        if not start < cues[key + "-finish"] < contact < end or (cuts and cuts[-1][1] > start):
            raise ValueError(f"Review capture boundaries for {key}")
        print(f"{key}: start {elapsed / FPS:.2f}s, contact {(elapsed + contact - start) / FPS:.2f}s")
        cuts.append((start, end, None))
        elapsed += end - start
    return cuts


if __name__ == "__main__":
    source, dest, log = capture_args(__doc__, "Sword forms")
    cues = {key: int(frame) for frame, key in re.findall(r"^(\d+)\s+([\w-]+)$", log, re.M)}
    movie(source, dest / "sword-forms.mp4", scenes(cues))
    stills(source, dest, cues)
