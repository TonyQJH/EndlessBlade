"""Package the native render_weapon_elements replay. See docs/ASSETS_MANIFEST.md."""

import re

from replay_media import capture_args, movie, pairs


LENGTH = 288  # Last 4.8 seconds of each fight; omit the intervening menus.
MATCHES = {
    "fire": "烈焰    /    寒冰    ·    旧木圆盾",
    "ward": "烈焰    /    寒冰    ·    抗火圆盾",
    "ice": "寒冰    /    烈焰",
    "shock": "雷霆    /    剧毒",
    "poison": "剧毒    /    雷霆",
    "light": "圣光    /    暗影",
    "dark": "暗影    /    圣光",
    "drain": "吸血    /    吸血",
}


def stills(source, dest, cues):
    # The figures next to each shield come from the observed HP at the
    # corresponding frames. The game already displays the impact values.
    def guard(key, title, ink):
        hp = cues[key + "-start"][1]
        first = hp - cues[key + "-guard"][1]
        total = hp - cues[key + "-end"][1]
        return key + "-guard", title, f"首击受伤 {first}    三击累计 {total}", ink

    pairs(source, dest / "element-guard.webp", [
        guard("fire", "旧木圆盾   ·   烈焰穿盾", "#ffa778"),
        guard("ward", "抗火圆盾   ·   抵消烈焰", "#9ef6d4"),
    ])
    pairs(source, dest / "weapon-elements.webp", [
        ("fire-counter", "寒冰反击", "物理 40 + 寒冰 30", "#84e6ff"),
        ("poison-counter", "雷霆反击", "物理 52 + 持续 41", "#ffdb70"),
        ("drain-guard", "敌方吸血", "穿盾 42    敌方恢复 15", "#ff98a6"),
        ("drain-counter", "我方吸血", "伤害 102    我方恢复 28", "#ff98a6"),
    ])


if __name__ == "__main__":
    source, dest, log = capture_args(__doc__, "Live elements")
    cues = {k: (int(f), int(hp)) for f, k, hp in re.findall(r"^(\d+)\s+(\S+)\s+HP (\d+)", log, re.M)}
    cuts = []
    for key, text in MATCHES.items():
        end = cues[key + "-end"][0]
        start = end - LENGTH
        if start < cues[key + "-start"][0] or end <= cues[key + "-follow"][0]:
            raise ValueError(f"Review capture boundaries for {key}")
        cuts.append((start, end, "敌方 " + text.replace("/", "/   我方")))
    movie(source, dest / "weapon-elements.mp4", cuts)
    stills(source, dest, cues)
