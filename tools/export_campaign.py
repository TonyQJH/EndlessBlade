"""Package a passing, in-memory Metal playthrough capture. See docs/ASH_BELL.md."""

import re
import subprocess
from pathlib import Path

from PIL import Image
import imageio_ffmpeg

from replay_media import ROOT, capture_parser, movie, read_capture


def sheet(images, dest, pages):
    panel = Image.new("RGB", (1444, 814), "#15191b")
    for index, name in enumerate(pages):
        with Image.open(images[name]) as frame:
            shot = frame.convert("RGB").resize((720, 405), Image.Resampling.LANCZOS)
            panel.paste(shot, ((index % 2) * 724, (index // 2) * 409))
    panel.save(dest, quality=93, method=6)


def giant_duels(source, dest):
    log = read_capture(source, "Giant capture")
    first = int(re.search(r"Direct frames: (\d+)-", log)[1])
    marks = {key: int(tick) for tick, key in re.findall(r"^(\d+)  ([a-z0-9-]+)$", log, re.MULTILINE)}
    shots = {key: source / (key + ".png") for key in marks}
    sheet(shots, dest / "giants.webp", ("bridge-0-cue", "bridge-0-hit", "cells-0-draw", "cells-2-bind"))
    for key in ("assist", "memories"):
        with Image.open(shots[key]) as frame:
            frame.convert("RGB").save(dest / (key + ".webp"), quality=94, method=6)
    # Open with the loaded axe, then show each complete exchange without
    # retiming the swings, the pauses on contact or their own sound beds.
    cuts = [(marks["bridge-0-draw"] - 42, marks["bridge-end"] + 1, None)]
    for room in ("cells", "tower", "engine"):
        cuts.append((marks[room + "-start"], marks[room + "-end"] + 1, None))
    movie(source, dest / "giant-duels.mp4", cuts, first_tick=first)


def main():
    parser = capture_parser(__doc__)
    parser.set_defaults(dest=ROOT / "docs/screenshots/m4")
    parser.add_argument("--motion", type=Path, help="Contact sheet from render_motion_library.gd")
    parser.add_argument("--sounds", type=Path, help="Dry UI bank audition generated with --preview")
    parser.add_argument("--giants", type=Path, help="Native frames from render_giant_duels.gd")
    args = parser.parse_args()
    source, dest = args.capture.resolve(), args.dest
    log = read_capture(source, "Campaign capture")
    match = re.search(r"Direct frames: (\d+)-(\d+)", log)
    if not match:
        raise ValueError("Expected a direct native capture with the frames option")
    start, end = map(int, match.groups())
    marks = {key: int(tick) for tick, key in re.findall(r"^(\d+)  ([a-z_-]+)$", log, re.MULTILINE)}
    if not (start < marks["name"] < marks["intro-throne"] < marks["lesson"] < marks["drawing"]
            < marks["spent"] < marks["diver-receipt"] < marks["roof"] < marks["trial"] < end):
        raise ValueError("Incomplete sequence or missing duel")
    dest.mkdir(parents=True, exist_ok=True)
    images = {key: source / f"{key}.png" for key in marks}
    # Sample 0.5 s after pressing super. At the full second marker a
    # phase insert may already cover the spent medallion with black bars.
    images["spent"] = source / "frames" / f"{marks['spent'] - 32:06d}.jpg"
    for name in ("title", "name", "intro-throne", "sacrifice-execute", "sacrifice-years", "lesson", "chart", "chest",
                 "portal_well-ride", "portal_elevator_up-ride", "drawing", "spent", "altar-insert_blade", "vault", "trial"):
        if name in images:
            with Image.open(images[name]) as image:
                image.convert("RGB").save(dest / (name + ".webp"), quality=94, method=6)
    sheet(images, dest / "journey.webp", ("title", "intro-throne", "portal_well-ride", "chest"))
    sheet(images, dest / "roads.webp", ("cistern", "gallery", "altar-insert_blade", "vault"))
    sheet(images, dest / "duel.webp", ("diver", "drawing", "spent", "roof"))
    if args.motion:
        with Image.open(args.motion) as motion:
            motion.convert("RGB").save(dest / "motion.webp", quality=94, method=6)
    if args.sounds:
        subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-loglevel", "error", "-y", "-i", args.sounds,
                        "-c:a", "libmp3lame", "-b:a", "224k", dest / "workshop.mp3"], check=True)
    if args.giants:
        giant_duels(args.giants.resolve(), dest)
    # Preserve the native audio through every cut. No simulated effects
    # or new captions; all pictures and timing are from one recording.
    for name, a, b in [("prologue", start, marks["gate"] + 1),
                       ("waterway", marks["gate"] + 1, marks["diver-receipt"] + 1),
                       ("towers", marks["diver-receipt"] + 1, end + 1)]:
        movie(source, dest / (name + ".mp4"), [(a, b, None)], first_tick=start)


if __name__ == "__main__":
    main()
