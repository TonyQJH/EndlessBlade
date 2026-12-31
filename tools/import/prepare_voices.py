"""Build the offline voice bank from the CC0 recordings in ASSETS_CREDITS.md.

    uv run --no-project --with soundfile --with scipy tools/import/prepare_voices.py /path/to/takes

The words below are edits of short recorded syllables, not transcriptions.
Cuts are in milliseconds in the original takes, before pitch and tempo changes.
"""
from io import BytesIO
from pathlib import Path
import sys
from zipfile import ZipFile

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt


RATE = 32000
AUDIO = Path(__file__).resolve().parents[2] / "assets/audio"
MONSTERS = "Voice Effects Zombie-Skeleton-Monster Human Male"


def samples(ms):
    return round(ms * RATE / 1000)


def load(source):
    x, rate = sf.read(source, always_2d=True)
    return resample_poly(x.mean(axis=1), RATE, rate)


def pitch(x, ratio):
    return resample_poly(x, 100, round(100 * ratio))


def cut(x, start, end):
    y = x[samples(start):samples(end)].copy()
    n = samples(7)
    ramp = np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    y[:n] *= ramp
    y[-n:] *= ramp[::-1]
    return y


def layer(x, y, delay, gain):
    offset = samples(delay)
    out = np.zeros(max(len(x), len(y) + offset))
    out[:len(x)] = x
    out[offset:offset+len(y)] += y * gain
    return out


def normalize(x):
    # Measure just the active portion, not leading silence or reverb tails.
    active = np.flatnonzero(np.abs(x) > np.max(np.abs(x)) * .045)
    window = x[active[0]:active[-1]+1]
    return x * (.164 / np.sqrt(np.mean(window ** 2)))


def render(dest, name, x, ratio=1.0, depth=0):
    y = pitch(x, ratio)
    y = sosfilt(butter(2, [62, 9600 - depth * 2500], btype="band", fs=RATE, output="sos"), y)
    if depth:
        low = sosfilt(butter(2, 980, fs=RATE, output="sos"), y)
        y = layer(y, pitch(low, .96), 13, depth * .36)
    # Short, dark stone reflections. Keep consonants dry and the final tail
    # short enough to fall away before a playable windup.
    dry = normalize(y)
    wet = sosfilt(butter(2, 3300, fs=RATE, output="sos"), dry)
    y = dry
    for ms, gain in [(36, .17), (61, -.12), (84, .08), (119, .048), (157, .025)]:
        y = layer(y, wet, ms, gain)
    y = .79 * np.tanh(y * 1.39)
    y[-samples(15):] *= np.linspace(1, 0, samples(15))
    assert np.isfinite(y).all() and .21 < len(y) / RATE < 1.85, name
    path = dest / (name + ".ogg")
    sf.write(path, y, RATE, subtype="VORBIS", compression_level=.37)
    decoded = load(path)
    print("%-15s %.3f s   peak %.1f dB   rms %.1f dB" % (
        name, len(y) / RATE, 20*np.log10(abs(decoded).max()), 10*np.log10(np.mean(decoded**2))))


def build(source):
    dest = AUDIO / "voices"
    dest.mkdir(exist_ok=True)
    # Manuel Senfft: separate the stressed, answering and trailing syllables
    # at the quiet intervals between them. A shared vocabulary, different cadence.
    parts = {
        "a": ("attack_01", 8, 553), "b": ("attack_02", 0, 263),
        "c": ("attack_02", 295, 617), "d": ("attack_03", 105, 631),
        "e": ("selected_02", 20, 337), "f": ("selected_02", 341, 586),
        "g": ("annoyed_01", 17, 373), "h": ("annoyed_01", 381, 730),
        "i": ("annoyed_02", 8, 501), "j": ("acknowledge_03", 0, 342),
        "k": ("acknowledge_03", 346, 652), "l": ("acknowledge_04", 8, 173),
        "m": ("acknowledge_04", 196, 567), "n": ("ready", 0, 421),
    }
    syllables = {k: normalize(cut(load(source / (take+".wav")), a, b))
                 for k, (take, a, b) in parts.items()}
    for name, phrase, ratio, depth in [
        ("gate", "g kc", .93, .25), ("reply", "lb", .88, .65),
        ("stand", "bj h", .91, .35), ("pursue", "le i", 1.10, .15),
        ("watch", "fk b", 1.04, .20), ("steel", "ge m", .88, .80),
        ("oath", "dj f", .92, .80), ("yield", "c gk", .81, 1.0),
        ("defy", "lf", .90, .55), ("last", "n a", .80, 1.0),
    ]:
        phrase_audio = []
        for char in phrase:
            if char == " ":
                phrase_audio.append(np.zeros(samples(82)))
            else:
                phrase_audio.extend((syllables[char], np.zeros(samples(9))))
        render(dest, name, np.concatenate(phrase_audio), ratio, depth)

    # Two further performers for the armoured fighters. Remove the long
    # studio handles so the exertion lands on the attack, not after it.
    with ZipFile(source / "yelling sounds.zip") as archive:
        for name, take, start, end, speed in [
            ("helm_push", "3grunt4", 246, 498, .83),
            ("helm_hurt", "3grunt2", 255, 960, .95),
            ("helm_fall", "3grunt6", 370, 1410, .87),
            ("hall_push", "yell6", 310, 995, .93),
            ("hall_hurt", "yell3", 410, 1220, .79),
            ("hall_fall", "yell5", 395, 1680, .95),
        ]:
            raw = load(BytesIO(archive.read(f"yelling sounds/{take}.wav")))
            render(dest, name, cut(raw, start, end), speed, .80)

    with ZipFile(source / (MONSTERS+".zip")) as archive:
        def voice(name):
            return normalize(load(BytesIO(archive.read(f"{MONSTERS}/{name}.wav"))))

        for filename, take, speed in [
            ("effort", "humanYell3", .87), ("exhale", "humanYell5", .80),
            ("wound", "humanDeath1", .94), ("fall", "humanDeath2", .90),
            ("snarl", "zombieYell2", .80), ("rasp", "zombieYell8", .72),
            ("rattle", "zombieDeath3", .76), ("growl", "zombieDeath1", .61),
        ]:
            render(dest, filename, voice(take), speed, .28)

        roar = normalize(cut(load(AUDIO / "cc0/demon_roar.mp3"), 0, 875))
        howl = normalize(cut(load(AUDIO / "cc0/demon_howl.mp3"), 0, 1200))
        # Independent attacks, not just playback rate changes on the same roar.
        render(dest, "stone", layer(voice("zombieYell3"), roar, 138, .91), .72, 1.0)
        render(dest, "quarry", layer(roar, voice("zombieDeath4"), 265, .83), .67, .85)
        render(dest, "feral", layer(voice("zombieYell5"), howl, 86, .80), .94, .35)
        render(dest, "fang", layer(voice("zombieYell4"), roar, 174, .90), .90, .52)
        render(dest, "hollow", layer(howl, voice("zombieYell7"), 132, .84), .90)
        render(dest, "echo", layer(voice("zombieDeath2"), howl, 182, .64), 1.09)
        machine = layer(voice("zombieDeath4"), voice("zombieYell6"), 414, .80)
        machine *= .36 + .64 * np.cos(2 * np.pi * 61 * np.arange(len(machine)) / RATE)
        render(dest, "iron", machine, .73, .92)


if __name__ == "__main__":
    build(Path(sys.argv[1]))
