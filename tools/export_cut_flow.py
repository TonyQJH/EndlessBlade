"""Export six continuous exchanges from test_cut_flow.gd, optionally beside an earlier take."""

from contextlib import closing
from pathlib import Path
import re

import imageio_ffmpeg as ffmpeg
from PIL import Image, ImageDraw, ImageFont

from replay_media import FONT, FPS, capture_parser, movie, pairs, read_capture


DUELS = ("sword", "heavy", "paired", "staff", "wall", "giant")


def cues(source):
    log = read_capture(source, "Cut flow")
    return {key: int(frame) for frame, key in re.findall(r"^(\d+)\s+([\w-]+)$", log, re.M)}


def scenes(marks):
    cuts = []
    for key in DUELS:
        start = marks[f"{key}-start"]
        end = marks[f"{key}-end"] + 1
        if not start < marks[f"{key}-meet0"] < marks[f"{key}-break"] < marks[f"{key}-hit1"] < end:
            raise ValueError(f"Missing or out-of-order exchange: {key}")
        if cuts and cuts[-1][1] > start:
            raise ValueError(f"Overlapping exchanges: {key}")
        print(f"{key}: {sum(b - a for a, b, _ in cuts) / FPS:.2f}s")
        cuts.append((start, end, None))
    return cuts


def comparison(before, after, marks, dest):
    # Refuse to compare a retimed cut, a different defense or an incomplete take.
    if cues(before) != marks:
        raise ValueError("The reference and current take must have identical frame cues")
    ranges = [
        ("sword-open0", "sword-open1"),  # dodge and follow-through
        ("heavy-break", "heavy-end"),   # repeat, reverse, airborne finish
        ("paired-open3", "paired-break"),  # scoop past the raised shield
        ("giant-open0", "giant-open2"),  # free swing then a checked return
    ]
    selected = {n for first, last in ranges for n in range(marks[first], marks[last], 2)}
    width, height, cap = 416, 234, 34
    header = Image.new("RGB", (2 * width + 2, height + cap), "#101921")
    draw = ImageDraw.Draw(header)
    font = ImageFont.truetype(FONT, 18)
    columns = [(before, "改动前", "#c6d1dd"), (after, "改动后", "#ffcf82")]
    for i, (_, text, ink) in enumerate(columns):
        draw.text((i * (width + 2) + width // 2, cap // 2), text, font=font, fill=ink, anchor="mm")
    frames = []
    with closing(ffmpeg.read_frames(str(before.with_suffix(".avi")))) as old, \
            closing(ffmpeg.read_frames(str(after.with_suffix(".avi")))) as new:
        next(old)
        next(new)
        for n, pair in enumerate(zip(old, new)):
            if n not in selected:
                continue
            frame = header.copy()
            for index, data in enumerate(pair):
                image = Image.frombytes("RGB", (1280, 720), data)
                frame.paste(image.resize((width, height), Image.Resampling.LANCZOS), (index * (width + 2), cap))
            frames.append(frame)
            if len(frames) == len(selected):
                break
    if len(frames) != len(selected):
        raise ValueError("Truncated reference or current take")
    # Half the samples, unchanged playback speed. Avoid cumulative millisecond rounding.
    times = [round(i * 2000 / FPS) for i in range(len(frames) + 1)]
    path = dest / "cut-flow-compare.webp"
    frames[0].save(path, save_all=True, append_images=frames[1:], loop=0, quality=67, method=4,
                   duration=[b - a for a, b in zip(times, times[1:])])
    print(f"{path}: {len(frames)} paired frames, {times[-1] / 1000:.2f}s")
    # Larger stills for comparing poses in viewers without animated WebP.
    shots = [("heavy-sweep1", "巨灵锈剑"), ("sword-pass0", "锈甲卫兵"),
             ("paired-load3", "暗影刺客"), ("giant-load1", "黑铁魔像")]
    pairs(Path(), dest / "cut-flow.webp", [
        (folder / key, title, label, ink) for key, title in shots for folder, label, ink in columns
    ])


if __name__ == "__main__":
    parser = capture_parser(__doc__)
    parser.add_argument("--before", type=Path, help="Matching earlier capture for the side-by-side preview")
    args = parser.parse_args()
    frames = cues(args.capture)
    args.dest.mkdir(parents=True, exist_ok=True)
    movie(args.capture, args.dest / "cut-flow.mp4", scenes(frames))
    if args.before:
        comparison(args.before, args.capture, frames, args.dest)
