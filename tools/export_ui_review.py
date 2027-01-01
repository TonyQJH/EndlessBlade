"""Package native 720p UI captures, optionally with matching pre-change views."""
import argparse
from pathlib import Path
import re

from PIL import Image, ImageOps


DEST = Path(__file__).resolve().parents[1] / "docs/screenshots/m35/ui"
SCENES = {
    "menus": {
        "entry": "castle-entry", "trial": "try-on", "helm": "helm-inspection",
        "starter": "wardrobe", "equipment": "equipment", "shop": "weapon-inspection",
        "panorama": "panorama", "shop_list": "shop-list", "ring": "ring", "reach": "lance",
        "empty": "shortfall", "reward": "mastery", "stat_preview": "stat-preview",
        "pause": "pause", "runes": "rune-hints",
    },
    "modes": {
        "scout": "element-scout", "ward-shop": "element-shop", "counter-kit": "practice",
        "trial-first": "trial", "trial-second": "trial-next", "journal-earned": "chronicle",
        "victory": "chronicle-receipt", "反击与连招": "combos", "元素与抗性": "element-guide",
    },
    "codex": {"iron_guard_tell": "codex-guard", "void_stalker_tell": "codex-preview"},
    "exchanges": {"voice-settings": "voice-settings", "assassin-book": "codex-opening"},
    "cuts": {"sword-hit4": "counter"},
}


def frame(folder, key):
    with Image.open(folder / f"{key}.png") as image:
        if image.size != (1280, 720):
            raise ValueError(f"Expected a full 1280×720 frame: {image.filename}")
        return image.convert("RGB")


def comparison(dest, pairs, gray=False):
    width, height = (320, 180) if gray else (1280, 720)
    sheet = Image.new("RGB", (width * 2 + 4, (height + 4) * len(pairs) - 4), "#5a6063")
    for row, pair in enumerate(pairs):
        for col, image in enumerate(pair):
            if gray:
                image = ImageOps.grayscale(image.resize((width, height), Image.Resampling.LANCZOS))
            sheet.paste(image, (col * (width + 4), row * (height + 4)))
    sheet.save(dest, quality=94, lossless=gray, method=5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in SCENES:
        parser.add_argument(key, type=Path, help=f"{key} PNG directory")
    parser.add_argument("--before", nargs=2, type=Path, metavar=("OLD_MENUS", "OLD_MODES"))
    parser.add_argument("--tour", type=Path, help="Optional render_armory_tour capture prefix (.avi and .log)")
    parser.add_argument("--dest", type=Path, default=DEST)
    args = parser.parse_args()
    images = {name: frame(getattr(args, group), key)
              for group, shots in SCENES.items() for key, name in shots.items()}
    args.dest.mkdir(parents=True, exist_ok=True)
    for name, image in images.items():
        image.save(args.dest / f"{name}.webp", quality=94, method=5)
    if args.before:
        pairs = [(frame(old, key), frame(new, key))
                 for old, new, keys in [
                     (args.before[0], args.menus, ["trial", "swing_windup", "equipment", "stat_preview"]),
                     (args.before[1], args.modes, ["trial-first", "反击与连招", "victory"]),
                 ] for key in keys]
        comparison(args.dest / "before-after.webp", pairs[:2])
        comparison(args.dest / "quarter-gray.webp", pairs, gray=True)
    if args.tour:
        from replay_media import movie, read_capture

        log = read_capture(args.tour, "Inspection")
        points = re.findall(r"^Inspection (in|out): (\d+)$", log, re.M)
        if [key for key, _ in points] != ["in", "out"]:
            raise ValueError("Expected one continuous armory tour")
        movie(args.tour, args.dest / "armory.mp4", [(int(points[0][1]), int(points[1][1]), None)])
    print(f"{len(images)} full frames, {2 if args.before else 0} comparisons in {args.dest}")


if __name__ == "__main__":
    main()
