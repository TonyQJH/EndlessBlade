"""Bake the original workshop UI Foley. No recordings, soundfonts or downloads.

python3 tools/import/prepare_ui_audio.py --preview /tmp/endlessblade-ui.wav
Requires NumPy and SciPy. All event timing and relative levels live here;
one UI voice can play even a purse, several coins and a buckle together.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, sosfilt

RATE = 48000
AUDIO = Path(__file__).resolve().parents[2] / "assets/audio"


def ms(t):
    return round(t * RATE / 1000)


def band(x, low, high):
    return sosfilt(butter(2, [low, high], "bandpass", fs=RATE, output="sos"), x)


def loudest(x, width=8):
    """RMS of the loudest short window, not the highest single sample."""
    n = min(ms(width), len(x))
    power = np.cumsum(np.r_[0., x * x])
    return np.sqrt(np.max(power[n:] - power[:-n]) / n)


def room(seed, taps):
    # Reflections off two different walls. The dry strike stays centred.
    ir = np.zeros(ms(185))
    tail = ir[ms(24):]
    tail[:] = np.random.default_rng(seed).normal(size=tail.size) * .016
    tail *= np.exp(-np.arange(tail.size) / ms(38))
    for delay, gain in taps:
        ir[ms(delay)] += gain
    return band(ir, 235, 4750)


WALLS = (
    room(35, [(8, .65), (19, -.39), (27, .26), (51, .19)]),
    room(93, [(11, .59), (16, .34), (32, -.31), (47, .21)]),
)

# (frequency ratios, relative excitation, attack noise band, noise level).
# A broad wooden case, the uneven modes of a clasp, and two close pairs
# of modes on the coin rim. Only the case flexes appreciably on impact.
OAK = ([1, 1.91, 2.83, 3.75, 5.57, 7.1], [1, .77, .46, .51, .25, .14], (165, 1700), .42)
IRON = ([1, 1.48, 1.81, 2.63, 3.34, 4.57, 5.82], [1, .82, .58, .71, .56, .38, .22], (580, 5100), .72)
BRASS = ([1, 1.013, 1.63, 2.48, 2.51, 3.81], [1, .49, .64, .53, .27, .22], (920, 7600), .48)


def render():
    rng = np.random.default_rng(0xEB518)
    bank = {}

    def strike(material, hz, decay):
        ratios, weights, noise_band, bite = material
        t = np.arange(ms(decay * 6)) / RATE
        phase = hz * t
        if material is OAK:
            phase += .32 * (1 - np.exp(-t / .005))
        x = np.zeros_like(t)
        for ratio, weight in zip(ratios, weights):
            mode = ratio * rng.uniform(.997, 1.003)
            envelope = np.exp(-1000 * t * mode ** .62 / decay)
            x += weight * envelope * np.sin(2 * np.pi * mode * phase + rng.uniform(-1.8, 1.8))
        grit = band(rng.normal(size=len(t)), *noise_band)
        x += bite * grit / np.std(grit) * np.exp(-t / .0032)
        return x * (1 - np.exp(-t / .00042))

    def brush(length, low, high, crest=.34, grain=.0):
        # A continuous bed and sparse asperities under one hand movement.
        # The high end disappears first as the glove releases pressure.
        n = ms(length)
        t = np.arange(n) / n
        dust = rng.normal(size=n)
        dust *= 1 + grain * (rng.random(n) < .012)
        x = band(dust, low, high * .56) + (1 - t) * band(dust, high * .56, high)
        return x * np.sin(.5 * np.pi * np.minimum(t / crest, (1 - t) / (1 - crest))) ** 2

    def cue(name, length, db, *layers, space=.14):
        # Layers: offset in ms, relative short-window amplitude, mono signal.
        dry = np.zeros(ms(length))
        for offset, gain, x in layers:
            start = ms(offset)
            stop = min(len(dry), start + len(x))
            dry[start:stop] += gain / loudest(x) * x[:stop - start]
        dry = np.tanh(.51 * dry / loudest(dry))
        dry = band(dry, 52, 9150)
        stereo = np.column_stack([dry + space * fftconvolve(dry, ir)[:len(dry)] for ir in WALLS])
        stereo[:ms(.4)] *= np.linspace(0, 1, ms(.4))[:, None]
        stereo[-ms(18):] *= np.linspace(1, 0, ms(18))[:, None] ** 2
        stereo *= 10 ** (db / 20) / loudest(stereo.mean(axis=1), 12)
        if not np.isfinite(stereo).all() or np.max(np.abs(stereo)) >= .65:
            raise ValueError(f"Check mix headroom for {name}")
        bank.setdefault(name, []).append(np.rint(stereo * 32767).astype("<i2"))

    # A finger on a brass edge, a wooden key, a two-stage sliding detent.
    # Small changes in contact position keep rapid navigation from rattling.
    for pitch in (1., .953, 1.039):
        cue("focus", 64, -32, (0, .67, strike(OAK, 344 * pitch, 6)),
            (1, .8, strike(IRON, 1180 * pitch, 7)), (0, .46, brush(28, 630, 4050)))
        cue("tap", 105, -25, (0, .89, strike(IRON, 635 * pitch, 10)),
            (2, 1, strike(OAK, 189 * pitch, 13)), (17, .22, strike(BRASS, 985 * pitch, 11)))
        cue("select", 150, -23.5, (0, .8, strike(OAK, 173 * pitch, 15)),
            (3, .47, brush(54, 420, 4100, .32, 11)), (24, .93, strike(IRON, 477 * pitch, 16)),
            (26, .37, strike(BRASS, 920 * pitch, 24)))
    for pitch in (1., .932):
        cue("page", 205, -25, (0, .57, strike(OAK, 254 * pitch, 8)),
            (1, .9, brush(142, 285, 4720, .38, 13)), (12, .86, brush(155, 90, 890, .55)),
            (95, .52, strike(OAK, 143 * pitch, 13)))
    cue("back", 181, -24, (0, .73, strike(IRON, 462, 10)), (1, .61, brush(115, 180, 2180)),
        (31, 1, strike(OAK, 137, 18)), (37, .55, strike(IRON, 277, 14)))
    cue("open", 306, -21, (0, .72, strike(IRON, 375, 19)), (2, .84, strike(OAK, 119, 27)),
        (6, .58, brush(196, 130, 2300, .38, 9)), (83, .91, strike(OAK, 163, 32)),
        (86, .55, strike(BRASS, 588, 39)), space=.23)
    cue("confirm", 238, -21, (0, 1, strike(OAK, 152, 24)), (1, .68, strike(IRON, 413, 19)),
        (29, .68, strike(BRASS, 735, 38)), (33, .34, strike(IRON, 365, 35)))

    # Buy: a seal and loose change lifting off the counter. Sell: the
    # opposite contour, loose coins swallowed by a soft, closing purse.
    for pitch in (1., 1.035):
        cue("buy", 339, -19.5, (0, 1, strike(OAK, 148, 21)), (2, .66, strike(IRON, 486, 18)),
            (9, .39, brush(134, 350, 3140, .44, 18)), (18, .61, strike(BRASS, 973 * pitch, 27)),
            (56, .78, strike(BRASS, 1217 * pitch, 33)), (69, .39, strike(IRON, 625, 11)),
            (113, .56, strike(BRASS, 1458 * pitch, 52)), space=.21)
        cue("sell", 287, -20, (0, .84, strike(BRASS, 1412 * pitch, 21)),
            (18, .49, strike(IRON, 637, 14)), (43, .85, strike(BRASS, 1074 * pitch, 25)),
            (79, .56, strike(BRASS, 858 * pitch, 19)), (34, .72, brush(174, 185, 2880, .5, 10)),
            (118, 1, strike(OAK, 125, 25)), (120, .36, strike(IRON, 361, 17)))

    def clasp(at):
        return [(at, .69, strike(IRON, 704, 11)), (at, .6, brush(104, 234, 4350, .59, 21)),
                (at + 67, 1, strike(OAK, 111, 28)), (at + 68, 1, strike(IRON, 311, 26)),
                (at + 88, .73, strike(IRON, 474, 31)), (at + 90, .42, strike(BRASS, 1003, 35))]

    cue("equip", 277, -19.5, *clasp(0), space=.21)
    cue("buy_equip", 408, -19.5, (0, .92, strike(OAK, 157, 17)),
        (2, .69, strike(BRASS, 973, 30)), (37, .82, strike(BRASS, 1217, 28)),
        (84, .59, strike(BRASS, 1458, 42)), *clasp(126), space=.21)
    cue("mastery", 524, -20, (0, 1, strike(OAK, 104, 33)), (1, .82, strike(IRON, 294, 63)),
        (11, .41, brush(269, 320, 3140, .44)), (69, .58, strike(BRASS, 587, 88)),
        (139, .5, strike(BRASS, 880, 87)), (148, .41, strike(IRON, 442, 88)), space=.34)
    cue("deny", 196, -22, (0, .8, strike(IRON, 242, 12)), (1, .95, strike(OAK, 137, 14)),
        (43, .4, brush(55, 270, 2400, .21, 17)), (63, 1, strike(OAK, 101, 17)),
        (64, .83, strike(IRON, 213, 15)), (65, .57, strike(IRON, 229, 14)), space=.08)

    # Opposite halves of a gate: the latch releases into wind; the wind
    # is already present when the boot and the bar settle on the far side.
    cue("travel_start", 525, -20.5, (0, .82, strike(IRON, 289, 29)),
        (4, 1, strike(OAK, 97, 35)), (53, .64, strike(IRON, 196, 41)),
        (56, .85, brush(444, 69, 730, .59)), (84, .45, brush(378, 230, 2410, .66)), space=.32)
    cue("travel_arrive", 492, -20, (0, .63, brush(344, 95, 1450, .11)),
        (42, .6, brush(160, 320, 3780, .28, 14)), (73, 1, strike(OAK, 91, 48)),
        (75, .74, strike(IRON, 223, 37)), (103, .49, strike(IRON, 334, 50)),
        (109, .29, strike(BRASS, 665, 72)), space=.36)
    return bank


def build():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dest", type=Path, default=AUDIO)
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    bank = render()
    index, clips, pos = {}, [], 0
    for name, takes in bank.items():
        index[name] = []
        for x in takes:
            index[name].append([pos, len(x)])
            clips.append(x)
            pos += len(x)
    args.dest.mkdir(parents=True, exist_ok=True)
    wavfile.write(args.dest / "ui.wav", RATE, np.vstack(clips))
    rows = [f'  "{key}": {json.dumps(value)}' for key, value in index.items()]
    (args.dest / "ui.json").write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8")
    print(f"{len(index)} cues, {len(clips)} takes, {pos / RATE:.3f} s, {pos * 4:,} PCM bytes")
    if args.preview:
        timeline = [np.zeros((ms(120), 2), dtype="<i2")]
        for name in ("open", "focus", "tap", "page", "select", "back", "confirm", "buy",
                     "buy_equip", "sell", "equip", "mastery", "deny", "travel_start", "travel_arrive"):
            print(f"{sum(map(len, timeline)) / RATE:.2f}s  {name}")
            repeated = name in ("focus", "tap", "select")
            for take in bank[name][:2 if repeated else 1]:
                timeline.extend((take, np.zeros((ms(118 if repeated else 258), 2), dtype="<i2")))
        wavfile.write(args.preview, RATE, np.vstack(timeline))


if __name__ == "__main__":
    build()
