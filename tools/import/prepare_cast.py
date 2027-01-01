"""Render the duel cast from CC0 performances. See ASSETS_CREDITS.md.

Pass the original prepare_voices.py source directory, bear.zip, t-rex_calls.mp3
and kenney_voiceoverFighter.zip. Durations and pitches are baked; no network,
speech synthesis service or voice processing is required on a phone.
"""

import argparse
from io import BytesIO
import json
from pathlib import Path
from zipfile import ZipFile

import numpy as np
import soundfile as sf
from scipy.ndimage import gaussian_filter1d
from scipy.signal import butter, fftconvolve, iirpeak, lfilter, resample_poly, sosfilt


RATE = 24000
AUDIO = Path(__file__).resolve().parents[2] / "assets/audio"

# Voice, register, entrance, two combat efforts, two wounds, last effort,
# fall, two interludes. A slash separates two phrases. Source keys:
# a-l = Senfft, x/y/g = HaelDB, h/z = ArcadeParty, b/r = animal recordings.
ACTORS = {
    "iron_guard":       ("watch", 1.00, "g/e",    "h3 h4 g5 g1 h2 hD1 a b"),
    "hedge_knight":     ("hide",   .95, "h4/b",   "h2 h5 g1 g3 h3 hD2 c k"),
    "cavalier":         ("steel", 1.04, "j/f",    "x1 x6 x2 x7 h5 x12 e g"),
    "rogue_knight":     ("steel",  .86, "sneer/k", "g5 g4 g2 g1 h4 y7 b i"),
    "knight_templar":   ("hall",   .89, "h2/d",   "y6 g1 g3 y7 h3 y4 f a"),
    "warden":           ("steel",  .81, "g1/c",   "g4 g5 y7 g3 g1 y3 e h"),
    "inferno_paladin":  ("ember",  .94, "i/a",    "x9 h4 x7 g1 h3 y6 c f"),
    "frost_paladin":    ("ice",    .90, "f/h",    "g1 g4 g3 y7 h4 g6 j d"),
    "storm_paladin":    ("steel", 1.01, "a",      "h4 x2 x9 x6 h3 x8 g b"),
    "venom_paladin":    ("hush",   .87, "l/g",    "x9 g4 h1 x7 g1 x11 h k"),
    "sun_champion":     ("hall",   .93, "e/c",    "g5 x1 g1 x7 y6 y3 k a"),
    "skeleton_knight":  ("bone",   .83, "z8/z4",  "z3 z10 z7 z2 z9 zd3 z4 z7"),
    "assassin":         ("hush",  1.05, "h3/l",   "h1 h2 h5 x1 h4 hD2 l e"),
    "wood_jester":      ("laugh", 1.05, "laugh/a", "x6 x9 x7 h1 x1 x14 i c"),
    "marrow_fiend":     ("bone",   .72, "z1/z3",  "z2 z9 z5 z3 z7 zd4 z8 zd2"),
    "shadow_reaver":    ("hush",   .81, "k",      "h2 g1 h3 h5 g5 hD1 j d"),
    "void_stalker":     ("shade",  .68, "z7/z9",  "z10 z8 z1 z4 z6 zd2 z3 z7"),
    "horned_guardian":  ("scale",  .86, "b1/z3",  "z7 z2 z1 z8 h1 zd1 b1 z3"),
    "rookbane":         ("steel",  .79, "h5/d",   "g4 g3 g1 h1 g5 y8 c i"),
    "plated_sorok":     ("scale",  .73, "z8/b2",  "z3 z5 z4 z7 z2 zd4 z1 b2"),
    "blood_sentinel":   ("scale",  .79, "r1",     "z2 z10 z9 z7 z8 zd3 b2 z4"),
    "brute":            ("scale",  .75, "b1/r2",  "z5 z2 z3 z8 h3 zd1 z5 b1"),
    "executioner":      ("beast",  .77, "r2/b1",  "z4 z7 z8 z5 z3 zd4 b1 z8"),
    "iron_warden":      ("rock",   .79, "b2/r5",  "z3 z9 z7 z2 z8 zd3 r1 b2"),
    "feral_troll":      ("beast",  .82, "r3",     "z3 z5 z2 z7 z4 zd1 b2 r2"),
    "iron_golem":       ("rock",   .75, "r4",     "z7 z2 z3 z9 z8 zd3 b1 r1"),
    "plated_golem":     ("crystal",.85, "r6",     "z8 z4 z1 z7 z3 zd4 r2 b1"),
    "stone_titan":      ("rock",   .67, "r7",     "z2 z4 z7 z3 z1 zd1 b2 r2"),
    "the_dark_knight":  ("hall",   .74, "3y3/g",  "y7 g1 g5 y6 g3 y8 a d"),
    "the_god_king":     ("hall",   .81, "j/i",    "y6 g5 g1 y7 g4 y5 h k"),
    "kuero":            ("scale",  .91, "z9/r1",  "z9 z5 z10 z2 z8 zd2 b1 r2"),
    "gortoel":          ("crystal",.71, "r8",     "z3 z7 z8 z1 z2 zd1 b2 r1"),
    "ealoseum":         ("shade",  .77, "b2/z8",  "z8 z7 z2 z10 z9 zd3 z4 b2"),
    "zero_mech":        ("motor",  .86, "ready",  "z10 z7 z8 z6 z2 zd4 begin fight"),
    "archarin":         ("hide",   .90, "h4/g",   "h5 h3 g3 g1 h4 g6 e f"),
    "wick_keeper":      ("ember",  .99, "a/f",    "h3 h4 g1 h5 g4 y4 d g"),
    "bell_founder":     ("hall",   .77, "b/e",    "g5 x1 g3 y7 y6 x8 a h"),
    "sluice_diver":     ("hush",  1.09, "l/j",    "h1 x6 x1 h5 g5 x14 i b"),
    "bone_fisher":      ("ice",    .79, "d/g",    "g4 h2 x9 g1 h3 hD1 l c"),
    "tide_bearer":      ("beast",  .73, "r1/b2",  "z5 z4 z7 z3 z9 zd4 r2 b1"),
    "mute_cantor":      ("steel",  .84, "h5/g3",  "g5 x2 x7 h3 g1 hD2 f k"),
    "stone_scribe":     ("bone",   .78, "z3/z8",  "z4 z7 z8 z5 z2 zd2 z7 z4"),
}
HUMAN = {"watch", "hide", "steel", "hall", "ice", "ember", "hush", "laugh"}
KEYS = ("inhale", "call", "attack", "attack2", "hurt", "hurt2", "resist", "fall", "second", "third")


def n(seconds):
    return round(RATE * seconds)


def read(path):
    data, rate = sf.read(path, always_2d=True)
    return resample_poly(data.mean(axis=1), RATE, rate)


def band(x, low, high):
    return sosfilt(butter(2, (low, high), fs=RATE, output="sos", btype="bandpass"), x)


def level(x, target=1):
    # Normalize voiced windows, not the quiet intake or isolated plosives.
    width = n(.025)
    energy = np.mean(np.pad(x, (0, -len(x) % width)).reshape(-1, width) ** 2, axis=1)
    return x * target / np.sqrt(np.percentile(energy[energy > energy.max() * .006], 79))


def fade(x, attack=.012, tail=.055):
    for part, span in ((x, attack), (x[::-1], tail)):
        count = min(n(span), len(x) // 3)
        part[:count] *= np.sin(np.linspace(0, np.pi / 2, count)) ** 2
    return x


def trim(x):
    gate = gaussian_filter1d(abs(x[::8]), 21)
    points = np.flatnonzero(gate > gate.max() * .046)
    return fade(x[max(0, 8 * points[0] - n(.028)):8 * points[-1] + n(.057)].copy())


def sources(args):
    clips = {}
    for code, name in zip("abcdefghijkl", (
        "attack_01", "attack_02", "attack_03", "annoyed_01", "annoyed_02", "acknowledge_03",
        "selected_02", "acknowledge_02", "acknowledge_04", "acknowledge_01", "ready", "selected_01"
    )):
        clips[code] = trim(read(args.takes / (name + ".wav")))
    for file in ("yelling sounds.zip", "Voice Effects Zombie-Skeleton-Monster Human Male.zip"):
        with ZipFile(args.takes / file) as archive:
            for entry in archive.namelist():
                stem = Path(entry).stem
                if not entry.endswith(".wav") or stem.startswith("."):
                    continue
                key = (stem.replace("humanDeath", "hD").replace("zombieDeath", "zd")
                       .replace("humanYell", "h").replace("zombieYell", "z")
                       .replace("1yell", "x").replace("3grunt", "g").replace("yell", "y"))
                clips[key] = trim(read(BytesIO(archive.read(entry))))
    inhale = band(read(args.takes / "breathing tired.wav"), 180, 6100)
    for i, start in enumerate((.04, 1.19, 2.36)):
        clips[f"air{i}"] = fade(inhale[n(start):n(start + .71)].copy(), .091, .21)
    clips["ghost"] = fade(read(args.takes / "ghostbreath.flac")[n(.98):n(1.75)], .18, .20)
    clips["sneer"] = fade(read(args.takes / "laugh-evil-1.ogg")[n(.86):n(1.73)], .06, .16)
    clips["laugh"] = fade(read(args.takes / "evil_cackle_laugh_1.ogg")[n(.14):n(1.42)], .035, .11)
    with ZipFile(args.bear) as archive:
        for i in (1, 2):
            clips[f"b{i}"] = trim(read(BytesIO(archive.read(f"flac/bear_0{i}.flac"))))
    with ZipFile(args.motor) as archive:
        for key in ("ready", "begin", "fight"):
            clips[key] = trim(read(BytesIO(archive.read(f"Audio/{key}.ogg"))))
    roars = read(args.roars)
    for i, (a, b) in enumerate([(0.22, 1.56), (2.37, 3.42), (4.28, 6.08), (15.68, 17.44),
                                 (19.47, 20.75), (23.13, 24.67), (26.66, 28.06), (36.61, 38.34)]):
        clips[f"r{i+1}"] = fade(roars[n(a):n(b)].copy(), .12, .28)
    clips["grind"] = trim(read(AUDIO / "cc0/gate_grind.ogg"))
    return clips


def pitch(x, speed):
    return resample_poly(x, 100, round(100 * speed))


def layer(x, y, at, gain):
    start = n(at)
    mix = np.zeros(max(len(x), start + len(y)))
    mix[:len(x)] = x
    mix[start:start+len(y)] += gain * y
    return mix


def texture(x, size, rng):
    """A continuous piece of air, grain or throat, never a hard loop."""
    if len(x) > size:
        offset = rng.integers(len(x) - size + 1)
        return fade(x[offset:offset + size].copy(), .04, .08)
    return np.pad(fade(x.copy(), .04, .09), (0, size-len(x)))


def servo(x, env, event):
    # A commutator accelerates, catches, then runs down. The old organic
    # efforts supply only the timing of the actuators, not their timbre.
    curve = [63, 118, 91, 135, 73]
    if event == "fall":
        curve = [116, 101, 66, 49, 26]
    elif event == "inhale":
        curve = [38, 57, 94, 121, 113]
    frequency = np.interp(np.linspace(0, 1, len(x)), [0, .28, .47, .73, 1], curve)
    phase = np.cumsum(2 * np.pi * frequency / RATE)
    gears = np.sin(phase) + .42 * np.sin(3*phase + .53*np.sin(7*phase))
    motor = gears * env * .42 + x * (.77 + .14 * np.cos(phase * .5))
    return layer(motor, band(motor, 190, 3190), .021, -.28)


def render(clips, voice, speed, name, event, seed):
    rng = np.random.default_rng(seed)
    human = voice in HUMAN
    effort = event in ("attack", "attack2", "hurt", "hurt2", "resist", "inhale")
    if event == "inhale":
        if human:
            name = "air" + str(rng.integers(3))
        elif voice in ("bone", "shade", "motor"):
            name = "ghost"
        else:
            name = rng.choice(["b1", "b2", "r2"])
    rate = speed * (1.04 if event.startswith("attack") else .94 if event == "fall" else 1.0)
    parts = [level(pitch(clips[k], rate)) for k in name.split("/")]
    x = parts[-1]
    if len(parts) == 2:
        # Leave a real hesitation between the warning and the command.
        x = np.concatenate([parts[0] * .67, np.zeros(n(rng.uniform(.075, .19))), x])
    # Reserve the reflection and slowed throat layer before the shortest
    # approach reaches the spoken cue.
    limit = dict(inhale=.62, call=2.24, fall=1.56, second=1.32, third=1.37, resist=.64).get(event, .49)
    if len(x) > n(limit):
        x = fade(x[:n(limit)].copy(), .012, .18)
    x = band(x, 83 if human else 55, 6850 if human else 5650)
    breath = level(texture(clips["air1" if human else "ghost"], n(.23), rng))
    if event == "call":
        x = layer(breath * .14, x, .12, 1)
    elif event == "fall":
        x = layer(x, breath, max(0, len(x)/RATE - .08), .21)
    # The performer's own amplitude controls the resonance and grit.
    env = np.interp(np.arange(len(x)), np.arange(0, len(x), 16),
                    gaussian_filter1d(abs(x[::16]), 20))
    env /= max(.001, np.percentile(env, 95))
    if not human and voice != "motor":
        # New recordings supply the throat, not a generic roar played
        # at a new rate. Keep the mouth movement from the original actor.
        backing = clips[rng.choice(["b1", "b2"])]
        if event == "call":
            backing = clips[rng.choice(["3y1", "2y5", "3y6"])]
        chest = level(band(pitch(backing, .53 + speed * .15), 58, 920))
        x += texture(chest, len(x), rng) * env * (.42 if voice == "beast" else .24)
    if voice in ("rock", "crystal", "motor"):
        grind = level(band(pitch(clips["grind"], rng.uniform(.63, .98)), 115, 1850))
        metal = texture(grind, len(x), rng) * env
        if voice == "motor":
            spoken = event in ("call", "second", "third")
            x = servo(x + .37 * metal if spoken else metal, env, event)
        else:
            x += .49 * metal
    if voice in ("hush", "shade", "bone", "ember"):
        air = clips["ghost" if voice in ("shade", "bone") else "air2"]
        x += (.27 if voice == "shade" else .12) * texture(level(air), len(env), rng) * env
    if voice in ("bone", "scale", "beast"):
        x = layer(x, level(band(pitch(x, .82), 105, 1620)), .031, .23)
    if voice in ("hall", "steel", "motor", "ice", "crystal"):
        # A short cavity colour rather than a metallic echo of every word.
        hz = dict(steel=501, hall=367, ice=815, motor=634, crystal=1062)[voice]
        resonance = lfilter(*iirpeak(hz * speed, 3.1, fs=RATE), x)
        x = band(x + .68 * resonance, 75, 5500)
    if voice == "shade":
        x = layer(x, pitch(x, 1.055), .052, .37)
    if event == "call" and not human:
        x *= np.interp(np.linspace(0, 1, len(x)), [0, .15, .43, .66, .87, 1], [.35, .68, 1.1, .91, .63, .05])
    if human:
        # Tame the upper edge of a loud consonant without dulling the
        # beginnings of quiet words.
        hiss = band(x, 4150, 9900)
        env = gaussian_filter1d(np.abs(hiss[::8]), 24)
        gain = np.interp(np.arange(len(x)), np.arange(0, len(x), 8), np.clip(2.0 * env, 0, .63))
        x -= gain * hiss
    else:
        # A small speaker loses the fundamental of a roar. Parallel
        # saturation fills its first audible harmonics without a sub boost.
        x += .43 * level(band(np.tanh(x * 1.3), 165, 1580))
    x = level(x, .169 if not effort else .148)
    # Small chamber in the helmet, longer reflected exhale at the gate.
    tail = .12 if effort else .30
    t = np.arange(n(tail)) / RATE
    ir = band(rng.normal(size=t.size), 210, 3800) * np.exp(-5.3 * t / tail)
    ir /= np.linalg.norm(ir)
    wet = .085 if effort else (.20 if voice in ("hall", "shade", "rock") else .13)
    x = layer(x, fftconvolve(x, ir), .026, wet)
    x = fade(.78 * np.tanh(1.35 * band(x, 53, 8600)), .009, .078)
    return x


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("takes", "bear", "roars", "motor"):
        parser.add_argument(name, type=Path)
    parser.add_argument("--dest", type=Path, default=AUDIO / "voices")
    args = parser.parse_args()
    clips = sources(args)
    index, frames, pos = {}, [], 0
    for actor, (voice, rate, intro, names) in ACTORS.items():
        part = {}
        for key, name in zip(KEYS, ["", intro, *names.split()], strict=True):
            seed = int.from_bytes((actor + key).encode(), "little")
            x = render(clips, voice, rate, name, key, seed)
            if not np.all(np.isfinite(x)) or not .2 < len(x) / RATE < 3.5 or np.max(abs(x)) >= .8:
                raise ValueError(f"Invalid take: {actor}/{key}")
            # Store the actual envelope every 40 ms so muting the actor
            # doesn't suppress a breath and slow devices don't poll audio.
            width = n(.040)
            env = np.sqrt(np.mean(np.pad(x, (0, -len(x) % width)).reshape(-1, width) ** 2, axis=1))
            part[key] = [pos, len(x), np.round(env * 100/env.max()).astype(int).tolist()]
            pos += len(x)
            frames.append(x)
        index[actor] = part
    args.dest.mkdir(parents=True, exist_ok=True)
    sf.write(args.dest / "cast.wav", np.concatenate(frames), RATE, subtype="PCM_16")
    rows = [f'  "{actor}": {json.dumps(part)}' for actor, part in index.items()]
    (args.dest / "cast.json").write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8")
    print(f"{len(index)} performers, {len(frames)} one-shots, {pos/RATE:.2f}s, {pos*2:,} PCM bytes")


if __name__ == "__main__":
    main()
