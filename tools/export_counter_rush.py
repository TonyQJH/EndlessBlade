"""Package the native counter replay and, optionally, the same gestures in an earlier build."""

from contextlib import closing
from pathlib import Path
import re
import subprocess
import tempfile

import imageio_ffmpeg as ffmpeg
from PIL import Image, ImageChops, ImageStat

from replay_media import FPS, capture_parser, movie, read_capture


SCENES = ("armory", "incoming", "rush", "paired", "stone")


def cues(source):
    log = read_capture(source, "Counter rush")
    marks = {key: int(frame) for frame, key in re.findall(r"^(\d+)\s+([\w-]+)$", log, re.M)}
    clip = source.with_suffix(".avi")
    count, _ = ffmpeg.count_frames_and_secs(str(clip))
    # MovieWriter can record startup frames before the first draw signal.
    # Never infer a match just from the duration: check a saved image at
    # every exchange against the actual video, including its final strike.
    offset = count - marks["stone-end"] - 3
    if offset < 0:
        raise ValueError("Truncated replay")
    marks = {key: index + offset for key, index in marks.items()}
    for key in ("armory-start", "incoming-meet0", "rush-hit1", "paired-hit3", "stone-hit5"):
        start = marks[key] / FPS
        size = (320, 180)
        with closing(ffmpeg.read_frames(str(clip), input_params=["-ss", f"{start:.7f}"])) as frames:
            info = next(frames)
            actual = Image.frombytes("RGB", info["size"], next(frames)).resize(size, Image.Resampling.LANCZOS)
        with Image.open(source / f"{key}.png") as png:
            expected = png.convert("RGB").resize(size, Image.Resampling.LANCZOS)
        error = sum(ImageStat.Stat(ImageChops.difference(actual, expected)).mean) / 3
        if error > 5:
            raise ValueError(f"{key} is not at the recorded frame ({error:.1f}); check for a resize or skipped draws")
    return marks


def compare(before, after, marks, dest):
    # Each take ends after the landing. Keep both at the native speed;
    # the earlier build spends longer recovering before it offers a cut.
    with tempfile.TemporaryDirectory(prefix="eb-rush-", dir=dest) as work:
        root = Path(work)
        for name, source, shots, label in [
            ("before", before, cues(before), "改动前    ·    三次闪避"),
            ("after", after, marks, "改动后    ·    三次闪避"),
        ]:
            end = shots["rush-end"] + 1
            movie(source, root / f"{name}.mp4", [(end - 3 * FPS, end, label)])
        (root / "takes.txt").write_text("file 'before.mp4'\nfile 'after.mp4'\n", encoding="ascii")
        preview = root / "counter-compare.mp4"
        subprocess.run([ffmpeg.get_ffmpeg_exe(), "-loglevel", "error", "-f", "concat",
                        "-i", root / "takes.txt", "-c", "copy", "-movflags", "+faststart", preview], check=True)
        if ffmpeg.count_frames_and_secs(str(preview))[0] != 6 * FPS:
            raise ValueError("Incomplete A/B replay")
        preview.replace(dest / preview.name)


def main():
    parser = capture_parser(__doc__)
    parser.add_argument("--before", type=Path, help="Optional pre-change counter capture prefix")
    args = parser.parse_args()
    marks = cues(args.capture)
    cuts = []
    for name in SCENES:
        start, end = marks[f"{name}-start"], marks[f"{name}-end"] + 1
        if cuts and cuts[-1][1] > start:
            raise ValueError(f"Overlapping takes at {name}")
        if name in ("rush", "paired", "stone"):
            if not start < marks[f"{name}-break"] < marks[f"{name}-hit1"] < marks[f"{name}-hit5"] < end:
                raise ValueError(f"Incomplete exchange: {name}")
        print(f"{name}: {sum(b - a for a, b, _ in cuts) / FPS:.2f}s")
        cuts.append((start, end, None))
    args.dest.mkdir(parents=True, exist_ok=True)
    movie(args.capture, args.dest / "counter-rush.mp4", cuts)
    with Image.open(args.capture / "rush-open.png") as frame:
        frame.save(args.dest / "counter-rush.webp", quality=94, method=5)
    if args.before:
        compare(args.before, args.capture, marks, args.dest)


if __name__ == "__main__":
    main()
