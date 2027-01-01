"""Export uncut encounters, plus a matched side view of the same footwork."""

from contextlib import closing
from pathlib import Path
import re
import subprocess
import tempfile

import imageio_ffmpeg as ffmpeg
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

from replay_media import FONT, FPS, SAMPLES_PER_FRAME, capture_parser, movie, read_capture


ROSTER = ("troll", "watch", "knives", "shaft", "plate", "stone", "oath", "king")
BEATS = ("start", "greet", "plant", "call", "challenge", "answer", "taunt", "wind", "coil", "evade",
         "finish", "contact", "resist", "support", "reply", "turn", "land", "end")
# Shot-relative frames. Neither track is retimed to match the other.
STEPS = (
    ("watch", "start", 0, "evade", 16),
    ("knives", "answer", -14, "evade", 17),
    ("shaft", "challenge", -15, "contact", 12),
    ("watch", "advance", -37, "support", 5),
    ("stone", "opening", -8, "land", 10),
)


def cues(source, scenes):
    log = read_capture(source, "Duel performance")
    bounds = re.search(r"^Direct frames: (\d+)-(\d+)$", log, re.M)
    if not bounds:
        raise ValueError(f"{source}: include 'frames' after the capture directory")
    first, last = map(int, bounds.groups())
    frames = source / "frames"
    if not all((frames / f"{n:06d}.jpg").is_file() for n in range(first, last + 1)):
        raise ValueError(f"Missing direct frames in {source}")
    marks = {key: int(n) for n, key in re.findall(r"^(\d+)\s+([\w-]+)$", log, re.M)}
    outcomes = dict(re.findall(r"^(\w+)  (HP .+)$", log, re.M))
    for scene in scenes:
        times = {key: marks[f"{scene}-{key}"] for key in BEATS}
        if scene not in outcomes or list(times.values()) != sorted(set(times.values())):
            raise ValueError(f"Missing beats for {scene}")
    for key, tick in marks.items():
        with Image.open(source / f"{key}.png") as ref, Image.open(frames / f"{tick:06d}.jpg") as frame:
            diff = ImageChops.difference(ref.convert("RGB"), frame.convert("RGB"))
            if sum(ImageStat.Stat(diff).mean) / 3 > 5:
                raise ValueError(f"Frame mismatch: {source} {key}")
    return marks, outcomes, first


def side_by_side(source, marks, outcomes, first, side, dest):
    scenes = {scene for scene, *_ in STEPS}
    profile, replay, side_first = cues(side, scenes)
    cuts = [[], []]
    for scene, begin, lead, end, tail in STEPS:
        origin = f"{scene}-start"
        for key in (*BEATS, begin, end):
            mark = f"{scene}-{key}"
            if (outcomes[scene] != replay[scene]
                    or marks[mark] - marks[origin] != profile[mark] - profile[origin]):
                raise ValueError(f"Different action or damage at {mark}")
        for track, times in zip(cuts, (marks, profile)):
            track.append((times[f"{scene}-{begin}"] + lead, times[f"{scene}-{end}"] + tail, None))
    with tempfile.TemporaryDirectory(dir=dest) as directory:
        work = Path(directory)
        left, right = work / "main.mp4", work / "side.mp4"
        movie(source, left, cuts[0], first_tick=first)
        movie(side, right, cuts[1], first_tick=side_first)
        output = work / "duel-footwork.mp4"
        subprocess.run([
            ffmpeg.get_ffmpeg_exe(), "-loglevel", "error", "-i", left, "-i", right,
            "-filter_complex", "[0:v]scale=960:540[l];[1:v]scale=960:540[r];[l][r]hstack[v]",
            "-map", "[v]", "-map", "0:a", "-c:a", "copy", "-c:v", "libx264", "-threads", "6",
            "-pix_fmt", "yuv420p", "-crf", "19", "-movflags", "+faststart", output,
        ], check=True)
        count, seconds = ffmpeg.count_frames_and_secs(str(output))
        if count != sum(b - a for a, b, _ in cuts[0]):
            raise ValueError("Incomplete side view")
        output.replace(dest / output.name)
        print(f"Footwork: {count} frames, {seconds:.2f}s")


def compare_troll(prior, dest, new_frames):
    """Both reels open with the same trial, before any menu or stage insert."""
    # The first frame of the guard in each archived reel, not a guessed
    # duration. Keep the extra impact holds in the new take at full speed.
    archived = ffmpeg.count_frames_and_secs(str(prior))[0]
    previous = {3677: 581, 7220: 996}.get(archived)
    if not previous:
        raise ValueError("--prior requires the 61.28s or 120.33s performance reel")
    with tempfile.TemporaryDirectory(dir=dest) as directory:
        command = [ffmpeg.get_ffmpeg_exe(), "-loglevel", "error", "-i", prior, "-i", dest / "duel-performance.mp4"]
        graph = []
        font = ImageFont.truetype(FONT, 23)
        for i, (caption, frames) in enumerate((("旧版", previous), ("新版", new_frames))):
            tag = Image.new("RGBA", (216, 46), (8, 12, 21, 246))
            ImageDraw.Draw(tag).text((108, 22), f"狂暴巨魔   ·   {caption}", font=font, fill="#ffe1a0", anchor="mm")
            path = Path(directory) / f"{i}.png"
            tag.save(path)
            command += ["-i", path]
            graph += [
                f"[{i}:v]trim=end_frame={frames},setpts=PTS-STARTPTS[v{i}]",
                f"[v{i}][{i+2}:v]overlay=(W-w)/2:6[o{i}]",
                f"[{i}:a]atrim=end_sample={frames*SAMPLES_PER_FRAME},asetpts=PTS-STARTPTS[a{i}]",
            ]
        graph.append("[o0][a0][o1][a1]concat=n=2:v=1:a=1[v][a]")
        output = Path(directory) / "duel-compare.mp4"
        subprocess.run(command + [
            "-filter_complex", ";".join(graph), "-map", "[v]", "-map", "[a]",
            "-c:v", "libx264", "-threads", "6", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
            "-c:a", "aac", "-b:a", "192k", output,
        ], check=True)
        count, seconds = ffmpeg.count_frames_and_secs(str(output))
        if count != previous + new_frames:
            raise ValueError("Incomplete comparison")
        output.replace(dest / output.name)
        print(f"Troll comparison: {count} frames, {seconds:.2f}s")
    return archived


def contact_review(prior, source, dest, marks, first):
    """Real-time, real mix first. Then matched, silent crops at 1/3 speed."""
    cuts = []
    for scene, lead, length in (("watch", 22, 90), ("knives", 25, 120), ("stone", 28, 165), ("king", 25, 105)):
        start = marks[f"{scene}-advance"] - lead
        if not start < marks[f"{scene}-contact"] < start + length - 10:
            raise ValueError(f"Missing final impact in {scene}")
        cuts.append((start, start + length, None))

    # The archived 7,220-frame take has different hit stops. Align each
    # beat separately, never the total running times. Both sides use the
    # same crop and all source frames, including the held ones.
    # cue, subject, archived frame, lead, length, crop x
    details = (
        ("king-challenge", "不死之王", 6411, 22, 48, 310),
        ("knives-challenge", "暗影刺客", 1932, 20, 40, 354),
        ("shaft-coil", "角盔守卫", 2923, 16, 44, 132),
        ("troll-coil", "狂暴巨魔", 349, 12, 36, 104),
        ("watch-advance", "锈甲卫兵", 1485, 9, 28, 284),
        ("stone-contact", "黑铁魔像", 5022, 13, 32, 504),
    )
    canvas = Image.new("RGB", (1280, 720), "#0b1016")
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.truetype(FONT, 28)
    draw.text((319, 49), "旧版", font=font, fill="#d6dce3", anchor="mm")
    draw.text((961, 49), "新版", font=font, fill="#ffe1a0", anchor="mm")
    normal = sum(end - start for start, end, _ in cuts)
    count = normal + 3 * sum(item[4] for item in details)
    with tempfile.TemporaryDirectory(dir=dest) as directory:
        work = Path(directory)
        hits = work / "hits.mp4"
        movie(source, hits, cuts, first_tick=first)
        output = work / "duel-contact.mp4"
        command = [
            ffmpeg.get_ffmpeg_exe(), "-loglevel", "error", "-i", hits,
            "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1280x720", "-r", str(FPS // 3), "-i", "pipe:0",
            "-filter_complex", f"[1:v]fps={FPS},scale=out_color_matrix=bt709,format=yuv420p[slow];"
            "[0:v][slow]concat=n=2:v=1:a=0[v]",
            "-map", "[v]", "-map", "0:a", "-af", f"apad=whole_len={count * SAMPLES_PER_FRAME}",
            "-c:v", "libx264", "-threads", "6", "-crf", "18", "-colorspace", "bt709",
            "-movflags", "+faststart", "-c:a", "aac", "-b:a", "192k", output,
        ]
        with subprocess.Popen(command, stdin=subprocess.PIPE) as writer:
            for key, name, old, lead, length, x in details:
                draw.rectangle((0, 626, 1279, 719), fill="#0b1016")
                draw.text((640, 670), f"{name}   ·   1/3 速", font=font, fill="#ebdfc9", anchor="mm")
                # Leave the two HUD rails outside the detail view.
                crop = (x, 72, x + 638, 604)
                seek = ["-ss", f"{(old - lead - 0.25) / FPS:.8f}"]
                with closing(ffmpeg.read_frames(str(prior), input_params=seek)) as frames:
                    if next(frames)["size"] != (1280, 720):
                        raise ValueError("Expected the archived 720p master")
                    for index in range(length):
                        tick = marks[key] - lead + index
                        frame = Image.frombytes("RGB", (1280, 720), next(frames))
                        canvas.paste(frame.crop(crop), (0, 94))
                        with Image.open(source / "frames" / f"{tick:06d}.jpg") as current:
                            canvas.paste(current.crop(crop), (642, 94))
                        writer.stdin.write(canvas.tobytes())
            writer.stdin.close()
            if writer.wait():
                raise subprocess.CalledProcessError(writer.returncode, command)
        if ffmpeg.count_frames_and_secs(str(output))[0] != count:
            raise ValueError("Incomplete contact review")
        output.replace(dest / output.name)
    print(f"Contact: {count} frames, {normal / FPS:.2f}s in real time, {count / FPS:.2f}s total")


def main():
    parser = capture_parser(__doc__)
    parser.add_argument("--side", type=Path, help="Capture prefix for the fixed profile camera")
    parser.add_argument("--prior", type=Path, help="Previous full performance reel (the 120.33s reel also produces close-ups)")
    args = parser.parse_args()
    if args.prior and args.prior.resolve() == (args.dest / "duel-performance.mp4").resolve():
        parser.error("Keep the previous reel outside the output directory")
    args.dest.mkdir(parents=True, exist_ok=True)
    marks, outcomes, first = cues(args.capture, ROSTER)
    cuts = []
    for scene in ROSTER:
        print(f"{scene}: {sum(b - a for a, b, _ in cuts) / FPS:.2f}s")
        cuts.append((marks[f"{scene}-start"], marks[f"{scene}-end"] + 1, None))
    movie(args.capture, args.dest / "duel-performance.mp4", cuts, first_tick=first)
    stills = Image.new("RGB", (1604, 904), "#0b1016")
    for i, key in enumerate(("troll-challenge", "knives-challenge", "stone-reply", "king-reply")):
        with Image.open(args.capture / f"{key}.png") as frame:
            stills.paste(frame.resize((800, 450), Image.Resampling.LANCZOS), (804 * (i % 2), 454 * (i // 2)))
    stills.save(args.dest / "duel-performance.webp", quality=93, method=6)
    with Image.open(args.capture / "frames" / f"{marks['king-contact'] + 3:06d}.jpg") as impact:
        impact.save(args.dest / "duel-contact.webp", quality=95, method=6)
    if args.side:
        side_by_side(args.capture, marks, outcomes, first, args.side, args.dest)
    if args.prior:
        archived = compare_troll(args.prior, args.dest, marks["troll-end"] + 1 - marks["troll-start"])
        if archived == 7220:
            contact_review(args.prior, args.capture, args.dest, marks, first)


if __name__ == "__main__":
    main()
