"""Compare two Godot impact or cast captures at matched loudness."""

import argparse
from pathlib import Path
import re
import subprocess
import tempfile

import imageio_ffmpeg as ffmpeg


FF = ffmpeg.get_ffmpeg_exe()


def measure(file, seconds, offset=0):
    proc = subprocess.run([
        FF, "-hide_banner", "-nostats", "-i", file, "-vn", "-af",
        f"atrim=start={offset}:duration={seconds},asetpts=PTS-STARTPTS,ebur128=peak=true",
        "-f", "null", "-",
    ], capture_output=True, text=True, check=True)
    summary = proc.stderr.rsplit("Summary:", 1)[-1]
    loudness = re.search(r"\bI:\s+(-?[\d.]+) LUFS", summary)
    peak = re.search(r"Peak:\s+(-?[\d.]+) dBFS", summary)
    if not loudness or not peak or float(loudness[1]) < -50:
        raise ValueError(f"No measurable mix: {file}")
    return float(loudness[1]), float(peak[1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old", type=Path)
    parser.add_argument("new", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--cast", action="store_true", help="16-second voice reels from render_cast_audio.gd")
    args = parser.parse_args()
    seconds = 16 if args.cast else 8
    title = "对手声音" if args.cast else "打击音效"
    for file in (args.old, args.new):
        if ffmpeg.count_frames_and_secs(str(file)) != (60 * seconds, seconds):
            raise ValueError(f"Expected a {seconds}-second 60 Hz capture: {file}")
    # Only attenuate. A compressor or per-blow matching would erase the
    # difference between a light slash, a block and a heavy finish.
    before, after = measure(args.old, seconds), measure(args.new, seconds)
    target = min(level - max(0, peak + 2) for level, peak in (before, after))
    filters = [
        f"[{i}:a]atrim=duration={seconds},asetpts=PTS-STARTPTS,volume={target-level:.2f}dB,"
        f"afade=t=out:st={seconds - .02}:d=0.02[a{i}]"
        for i, (level, _) in enumerate((before, after))
    ]
    filters.append("[a0][a1]concat=n=2:v=0:a=1[out]")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.output.parent) as tmp:
        dest = Path(tmp) / "comparison.mp3"
        subprocess.run([
            FF, "-loglevel", "error", "-i", args.old, "-i", args.new, "-filter_complex", ";".join(filters),
            "-map", "[out]", "-ar", "48000", "-ac", "2", "-c:a", "libmp3lame", "-b:a", "256k",
            "-metadata", f"title={title} · 旧版 0:00 / 新版 0:{seconds:02d}", dest,
        ], check=True)
        a, b = measure(dest, seconds), measure(dest, seconds, seconds)
        print(f"Old / new (LUFS, dBTP): {before} / {after}; decoded: {a} / {b}")
        if abs(a[0] - b[0]) > .3 or max(a[1], b[1]) > -1:
            raise ValueError("Loudness or peak mismatch")
        dest.replace(args.output)


if __name__ == "__main__":
    main()
