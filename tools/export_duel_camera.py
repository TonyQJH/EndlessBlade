"""Cut the native duel reel and optionally pair it with the same inputs in the wide setting."""

from contextlib import closing
from pathlib import Path
import re
import subprocess
import tempfile

import imageio_ffmpeg as ffmpeg
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

from replay_media import FONT, FPS, capture_parser, movie, read_capture


# Lead with the hammer lift. The other takes include the setup for the
# defense; never cut between the special, the decision and the reply.
REEL = {"hammer": "begin", "shield": "start", "paired": "wind0", "thrust": "wind0",
        "wall": "wind0", "feint": "wind1", "charge": "wind0", "crown": "start"}


def sync_errors(source, cue, index, count=1):
    """Compare the rendered PNG with decoded frames, allowing for MJPEG loss."""
    with Image.open(source / f"{cue}.png") as image:
        expected = image.convert("RGB").resize((320, 180), Image.Resampling.LANCZOS)
    params = ["-ss", f"{index / FPS:.8f}"]
    with closing(ffmpeg.read_frames(str(source.with_suffix(".avi")), input_params=params)) as frames:
        info = next(frames)
        for _ in range(count):
            rgb = Image.frombytes("RGB", info["size"], next(frames))
            diff = ImageChops.difference(rgb.resize(expected.size, Image.Resampling.LANCZOS), expected)
            yield sum(ImageStat.Stat(diff).mean) / 3


def cues(source):
    log = read_capture(source, "Duel camera")
    marks = {key: int(n) for n, key in re.findall(r"^(\d+)\s+([\w-]+)$", log, re.M)}
    aligned = {}
    for name in REEL:
        keys = ("start", "begin", "detail", "read", "meet", "counter", "hit1", "end")
        order = [marks[f"{name}-{key}"] for key in keys]
        if sorted(set(order)) != order:
            raise ValueError(f"Incomplete action: {name}")
        # Returning to the book pauses the tree, not MovieWriter. Locate
        # each take once, then verify the SAME offset from entry to return.
        key = f"{name}-detail"
        errors = list(sync_errors(source, key, marks[key] - 4, 24))
        offset = errors.index(min(errors)) - 4
        aligned.update({k: v + offset for k, v in marks.items() if k.startswith(name + "-")})
        for moment in ("start", "meet", "hit1", "end"):
            marker = f"{name}-{moment}"
            if min(errors) > 5.0 or next(sync_errors(source, marker, aligned[marker])) > 5.0:
                raise ValueError(f"{source}: mismatch at {marker}, check for skipped draws")
    results = re.findall(r"^\w+  \d+ dodges, .* dealt$", log, re.M)
    if len(results) != len(REEL):
        raise ValueError("Missing combat outcomes")
    return aligned, results


def compare(wide, close, marks, results, dest):
    broad, reference = cues(wide)
    if results != reference:
        raise ValueError("The two captures don't have the same combat results")
    with tempfile.TemporaryDirectory(dir=dest) as directory:
        work = Path(directory)
        cuts = [[], []]
        for name in ("hammer", "shield", "paired", "thrust", "charge", "crown"):
            first = f"{name}-begin"
            last = f"{name}-stab" if name in ("charge", "thrust") else f"{name}-meet"
            for moment in (f"{name}-detail", f"{name}-read", last):
                if broad[moment] - broad[first] != marks[moment] - marks[first]:
                    raise ValueError(f"Different action clocks at {moment}")
            for track, times in zip(cuts, (broad, marks)):
                track.append((times[first] - 18, times[last] + 21, None))
        movie(wide, work / "wide.mp4", cuts[0])
        movie(close, work / "close.mp4", cuts[1])
        header = Image.new("RGB", (1920, 60), "#10171f")
        draw = ImageDraw.Draw(header)
        font = ImageFont.truetype(FONT, 27)
        for x, label, color in ((480, "战斗特写：关", "#ced6df"), (1440, "战斗特写：开", "#efcf90")):
            draw.text((x, 29), label, font=font, fill=color, anchor="mm")
        header.save(work / "label.png")
        out = work / "duel-camera-compare.mp4"
        subprocess.run([
            ffmpeg.get_ffmpeg_exe(), "-loglevel", "error", "-i", work / "wide.mp4", "-i", work / "close.mp4",
            "-i", work / "label.png", "-filter_complex",
            "[0:v]scale=960:540[l];[1:v]scale=960:540[r];[l][r]hstack,pad=1920:600:0:60[p];[p][2:v]overlay[v]",
            "-map", "[v]", "-map", "1:a", "-c:a", "copy", "-c:v", "libx264", "-threads", "6",
            "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", out], check=True)
        count, duration = ffmpeg.count_frames_and_secs(str(out))
        if count != sum(b - a for a, b, _ in cuts[0]):
            raise ValueError("Incomplete comparison")
        out.replace(dest / out.name)
        print(f"Comparison: {count} frames, {duration:.2f}s")


def stills(source, dest):
    # duel-camera.webp is the earlier guard/readability comparison.
    sheet = Image.new("RGB", (1604, 904), "#0b1016")
    for i, cue in enumerate(("hammer-detail", "shield-detail", "thrust-stab", "crown-detail")):
        with Image.open(source / f"{cue}.png") as frame:
            sheet.paste(frame.resize((800, 450), Image.Resampling.LANCZOS), (804 * (i % 2), 454 * (i // 2)))
    sheet.save(dest / "duel-action-shots.webp", quality=93, method=6)


def main():
    parser = capture_parser(__doc__)
    parser.add_argument("--wide", type=Path, help="Second capture prefix with action shots off")
    args = parser.parse_args()
    marks, results = cues(args.capture)
    args.dest.mkdir(parents=True, exist_ok=True)
    clips = []
    for name, key in REEL.items():
        start = max(marks[f"{name}-start"], marks[f"{name}-{key}"] - 23)
        print(f"{name}: {sum(b - a for a, b, _ in clips) / FPS:.2f}s")
        clips.append((start, marks[f"{name}-end"] + 1, None))
    movie(args.capture, args.dest / "duel-camera.mp4", clips)
    stills(args.capture, args.dest)
    if args.wide:
        compare(args.wide, args.capture, marks, results, args.dest)


if __name__ == "__main__":
    main()
