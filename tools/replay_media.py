"""Package 720p Godot duel replays without retiming the action or the game mix."""

import argparse
from contextlib import closing
from pathlib import Path
import subprocess
import tempfile

import imageio_ffmpeg as ffmpeg
from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
FONT = ROOT / "assets/ui/citadel-sc.ttf"
FPS = 60
SAMPLES_PER_FRAME = 48000 // FPS


def capture_parser(description):
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("capture", type=Path, help="PNG directory alongside <directory>.avi and <directory>.log")
    parser.add_argument("--dest", type=Path, default=ROOT / "docs/screenshots/m35")
    return parser


def read_capture(source, suite):
    log = source.with_suffix(".log").read_text(encoding="utf-8")
    passed = any(line.startswith(suite + ":") and line.endswith(", 0 failed") for line in log.splitlines())
    if not passed or "ERROR:" in log:
        raise ValueError(f"A complete passing {suite} replay is required")
    with closing(ffmpeg.read_frames(str(source.with_suffix(".avi")))) as frames:
        info = next(frames)
    if info["fps"] != FPS or info["size"] != (1280, 720) or not info["audio_codec"]:
        raise ValueError("Expected a 1280×720, 60 fps capture with game audio")
    return log


def capture_args(description, suite):
    args = capture_parser(description).parse_args()
    source = args.capture.resolve()
    log = read_capture(source, suite)
    args.dest.mkdir(parents=True, exist_ok=True)
    return source, args.dest, log


def pairs(source, target, shots):
    """Place captions outside the uncropped frames, two shots to a row."""
    w, h, cap = 720, 405, 54
    canvas = Image.new("RGB", (2 * w + 4, (h + cap + 4) * (len(shots) // 2) - 4), "#080f16")
    draw = ImageDraw.Draw(canvas)
    title_font = ImageFont.truetype(FONT, 26)
    detail_font = ImageFont.truetype(FONT, 23)
    for i, (key, title, value, ink) in enumerate(shots):
        x, y = i % 2 * (w + 4), i // 2 * (h + cap + 4)
        draw.rectangle((x, y, x + w - 1, y + cap - 1), fill="#121f29")
        draw.text((x + 18, y + cap // 2), title, font=title_font, fill=ink, anchor="lm")
        draw.text((x + w - 18, y + cap // 2), value, font=detail_font, fill="#e4edf4", anchor="rm")
        with Image.open(source / f"{key}.png") as frame:
            canvas.paste(frame.resize((w, h), Image.Resampling.LANCZOS), (x, y + cap))
    canvas.save(target, quality=92, method=6)


def movie(source, clip, cuts, *, first_tick=None):
    """Each cut is (start frame, exclusive end frame, optional lower third).

    Direct Metal captures use process ticks for the image sequence and
    the same run's MovieWriter mix. Other reels use AVI frame indices.
    """
    command = [ffmpeg.get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-i", source.with_suffix(".avi")]
    direct = first_tick is not None
    track, audio_origin = 0, 0
    if direct:
        # Tick 1 corresponds to the first block of mixed audio.
        track, audio_origin = 1, 1
        command += ["-f", "image2pipe", "-framerate", str(FPS), "-c:v", "mjpeg", "-i", "pipe:0"]
    graph, streams = [], []
    total = 0
    with tempfile.TemporaryDirectory(prefix="eb-clips-", dir=clip.parent) as work:
        for i, (start, end, caption) in enumerate(cuts):
            if start < (first_tick or 0) or end <= start:
                raise ValueError(f"Invalid frame range: [{start}, {end})")
            # Feed only the selected images in playback order. Holding a
            # later take at the front of concat can buffer GB of earlier
            # decoded frames, even on a twelve-second comparison.
            begin = total if direct else start
            total += end - start
            video = (f"[{track}:v]trim=start_frame={begin}:end_frame={begin+end-start},setpts=PTS-STARTPTS,"
                     "scale=in_range=pc:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p")
            if caption:
                label = Image.new("RGBA", (406, 54), (10, 19, 27, 214))
                ImageDraw.Draw(label).text((19, 26), caption, font=ImageFont.truetype(FONT, 22),
                                           fill="#edf3f9", anchor="lm")
                path = Path(work) / f"{i}.png"
                label.save(path)
                index = command.count("-i")
                command += ["-i", path]
                graph.append(video + f"[x{i}]")
                video = f"[x{i}][{index}:v]overlay=146:624"
            graph.append(video + f"[v{i}]")
            first = (start - audio_origin) * SAMPLES_PER_FRAME
            stop = (end - audio_origin) * SAMPLES_PER_FRAME
            graph.append(f"[0:a]aresample=48000,atrim=start_sample={first}:end_sample={stop},asetpts=PTS-STARTPTS,"
                         f"afade=t=in:d=0.015,afade=t=out:st={(end-start)/FPS-0.02:.6f}:d=0.02[a{i}]")
            streams.append(f"[v{i}][a{i}]")
        graph.append("".join(streams) + f"concat=n={len(streams)}:v=1:a=1[v][a]")
        output = Path(work) / clip.name
        command += [
            "-filter_complex", ";".join(graph), "-map", "[v]", "-map", "[a]",
            "-c:v", "libx264", "-threads", "6", "-crf", "19" if direct else "22",
            "-maxrate", "5400k" if direct else "3650k", "-bufsize", "8200k" if direct else "5700k",
            "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
            "-movflags", "+faststart", "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", output,
        ]
        if direct:
            with subprocess.Popen(command, stdin=subprocess.PIPE) as writer:
                for start, end, _ in cuts:
                    for tick in range(start, end):
                        writer.stdin.write((source / "frames" / f"{tick:06d}.jpg").read_bytes())
                writer.stdin.close()
                if writer.wait():
                    raise subprocess.CalledProcessError(writer.returncode, command)
        else:
            subprocess.run(command, check=True)
        count, duration = ffmpeg.count_frames_and_secs(str(output))
        if count != total or abs(duration - count / FPS) > 1 / FPS:
            raise ValueError(f"Expected {total} frames at {FPS} fps, got {count} in {duration}s")
        output.replace(clip)
    print(f"{clip}: {count} frames, {duration:.2f}s, {clip.stat().st_size / 2**20:.2f} MiB")
