"""Bake the duel Foley into a frame-indexed stereo WAV. No DSP on the hit frame.

Pass the CC0 archives listed in docs/ASSETS_MANIFEST.md. Only the selected
audio members are read; the downloads are not part of the game.
"""

import argparse
from functools import cache
from io import BytesIO
import json
from pathlib import Path
import subprocess
from zipfile import ZipFile

import numpy as np
import soundfile as sf
from scipy.signal import butter, fftconvolve, iirpeak, lfilter, resample_poly, sosfilt


RATE = 48000
AUDIO = Path(__file__).resolve().parents[2] / "assets/audio"
sources = {}
bank = {}


def ms(time):
    return round(time * RATE / 1000)


def index_sources(archives):
    for path in archives:
        if path.suffix == ".7z":
            # Independent.nu. Also accept an unpacked hits/ on non-BSD tar systems.
            for i in (6, 10, 12, 13, 14, 15, 16, 17, 18, 23, 30):
                name = f"hit{i:02d}"
                sources[name] = subprocess.check_output(
                    ["bsdtar", "-xOf", path, f"hits/{name}.mp3.flac"])
        elif path.is_dir():
            for file in path.glob("hit*.mp3.flac"):
                sources[file.name.split(".")[0]] = file.read_bytes()
        else:
            with ZipFile(path) as archive:
                # Both rubberduck packs contain misc_01..03. Only the RPG
                # recordings have the short attack and low bloom used below.
                rpg = "item_stone_01.ogg" in archive.namelist()
                for key in archive.namelist():
                    file = Path(key)
                    if file.suffix not in (".ogg", ".wav") or file.name.startswith("."):
                        continue
                    if file.name.startswith("misc_") and not rpg:
                        continue
                    if file.stem in sources:
                        raise ValueError(f"Duplicate sound in source archives: {file.stem}")
                    sources[file.stem] = archive.read(key)


@cache
def source(name):
    path = AUDIO / "cc0" / name if name not in sources else BytesIO(sources[name])
    data, rate = sf.read(path, always_2d=True)
    return resample_poly(data.mean(axis=1), RATE, rate)


def band(x, low, high):
    return sosfilt(butter(2, [low, high], btype="bandpass", fs=RATE, output="sos"), x)


def window_peak(x, width=10):
    # Gain-match the loudest short window rather than the single sharpest sample.
    n = min(len(x), ms(width))
    energy = np.cumsum(np.r_[0.0, x * x])
    return np.sqrt(np.max(energy[n:] - energy[:-n]) / n)


def trim(x, attack, release):
    for length, part in ((attack, x), (release, x[::-1])):
        n = min(len(x), ms(length))
        part[:n] *= np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    return x


def take(name, start, length, speed=1.0, low=70, high=8400, reverse=False):
    # Source times precede the tape-speed change. Cutting before filtering
    # avoids a second knock or a long silent lead-in from the original take.
    piece = source(name)[ms(start):ms(start + length)]
    if not len(piece):
        raise ValueError(f"Empty cut: {name} at {start} ms")
    y = resample_poly(piece[::-1] if reverse else piece, 100, round(speed * 100))
    return trim(band(y, low, high), 0.45, 13)


def pressure(hz, decay):
    # A short, damped pressure wave under the recorded blow. The first
    # few cycles are audible even when the speaker rolls off below 120 Hz.
    t = np.arange(ms(decay * 6)) / RATE
    phase = 2 * np.pi * (hz * t + 0.72 * (1 - np.exp(-125 * t)))
    y = np.sin(phase) + 0.41 * np.sin(1.94 * phase) + 0.19 * np.sin(3.35 * phase)
    return trim(y * np.exp(-1000 * t / decay), 1.5, 12)


def ring(metal, root, decay):
    # The recorded attack excites several inharmonic modes. High modes
    # decay fastest. No single fixed-frequency oscillator carries the tail.
    y = np.zeros(ms(5 * decay))
    n = min(len(y), len(metal), ms(24))
    drive = trim(metal[:n].copy(), 0.2, 12)
    for ratio, weight in ((1, 1), (1.54, .80), (2.19, .58), (2.23, .37), (3.72, .32), (5.33, .16)):
        hz = ratio * root
        q = np.pi * hz * decay * .001 / ratio ** .72
        mode = lfilter(*iirpeak(hz, q, fs=RATE), np.pad(drive, (0, len(y) - n)))
        y += mode * (weight / max(window_peak(mode), 1e-8))
    return y


def room(delay, taps):
    # Short stereo stone reflections. Keep bass and the initial impact
    # in the centre; summing the two channels must not erase a contact.
    ir = np.zeros(ms(216))
    rng = np.random.default_rng(delay)
    t = np.arange(len(ir) - ms(32)) / RATE
    ir[ms(32):] = rng.normal(size=t.size) * np.exp(-t * 25) * .022
    for at, gain in taps:
        ir[ms(at)] += gain
    return band(ir, 210, 4900)


ROOM = (
    room(51, [(12, .64), (21, -.45), (36, .35), (55, .26), (73, -.18)]),
    room(73, [(16, .61), (25, -.47), (32, .39), (51, -.27), (79, .18)]),
)


def cue(name, length, *layers, depth=.18, drive=.43):
    """Layers are (delay in ms, relative level, mono source)."""
    dry = np.zeros(ms(length))
    for delay, gain, x in layers:
        start = ms(delay)
        n = min(len(x), len(dry) - start)
        dry[start:start + n] += x[:n] * (gain / max(window_peak(x[:n]), 1e-8))
    if name.startswith("strike/"):
        # The edge speaks first. A compressed, low-mid recording follows
        # during the load on the body, before movement resumes. Keep it in
        # this stem so one cut cannot steal another voice from the pool.
        _, technique, index = name.split("/")
        lag, speed, gain = {
            "slash": (13, .86, .79), "blunt": (17, .68, .98),
            "stab": (11, .91, .76), "kick": (14, .79, .93), "bash": (16, .74, .77),
        }[technique]
        hit = take("punch_thud.wav", 0, 96, speed + int(index) * .035, 83, 1200)
        hit = np.tanh(1.25 * hit / window_peak(hit))
        start = ms(lag + int(index))
        dry[start:start+len(hit)] += gain * hit / window_peak(hit)
    # Only the material should still be ringing as the arm comes back.
    # Suppress the long low tail of the source punches before adding the room.
    if name.startswith("strike/") or name.startswith("surface/flesh/"):
        hold = ms(21 if name.startswith("surface/") else 42)
        release = ms(19 if name.startswith("surface/") else 43)
        dry[hold:] *= np.exp(-np.arange(len(dry) - hold) / release)
    elif name.startswith("surface/plate/"):
        # A chest plate knocks once. Damp the shell after the first
        # resonant cycle, well before a flurry's returning edge.
        dry[ms(42):] *= np.exp(-np.arange(len(dry) - ms(42)) / ms(76))
    dry = band(dry, 42, 10500)
    dry = .84 * np.tanh(dry * (drive / (.84 * window_peak(dry, 12))))
    stereo = np.column_stack([dry + depth * fftconvolve(dry, ir)[:len(dry)] for ir in ROOM])
    stereo *= min(1, .82 / np.max(np.abs(stereo)))
    for x in stereo.T:
        trim(x, .35, 22)
    if not np.isfinite(stereo).all():
        raise ValueError(name)
    bank.setdefault(name, []).append(stereo)


def strike_layers():
    # In each row the first cut is the bite, the next is the follow-through.
    # Different performances, not three transpositions of the same hit.
    for i, (hit, start, scrape, slide) in enumerate([
        (10, 55, 6, 17), (14, 134, 4, 167), (17, 133, 1, 268)
    ]):
        cue(f"strike/slash/{i}", 210,
            (0, .94, take(f"hit{hit}", start, 88, 1.10, 200, 4900)),
            (1, .73, take("wood_02", 1, 53, (.78, .66, .87)[i], 170, 3200)),
            (2, 1.05, pressure((98, 89, 106)[i], 27)),
            (5 + 2*i, .32, take(f"sword.{scrape}", slide, 76, .59, 1400, 5200)))
    for i, (wood, start, hit, at) in enumerate([
        ("wood_hammer_02", 5, 16, 251), ("wood_hit_04", 10, 13, 171), ("wood_slam_01", 24, 18, 238)
    ]):
        cue(f"strike/blunt/{i}", 238,
            (0, .93, take(wood, start, 118, .85, 120, 3000)),
            (0, .65, take("hammer_04", 7, 55, .65 + .08*i, 330, 4800)),
            (2, 1.13, pressure(68 + 4*i, 37)),
            (9 + i, .50, take(f"hit{hit}", at, 116, .87, 130, 1800)))
    for i, (steel, start, hit, at) in enumerate([(2, 31, 10, 55), (8, 148, 12, 161), (7, 121, 15, 153)]):
        cue(f"strike/stab/{i}", 187,
            (0, .67, take(f"sword_clash.{steel}", start, 36, .53, 820, 5000)),
            (0, .79, take("wood_hit_06", 15, 42, .85 + .07*i, 220, 4200)),
            (2, 1.09, pressure(99 - 6*i, 24)),
            (7 + i, .63, take(f"hit{hit}", at, 80, 1.18, 170, 3400)),
            (20, .29, take("creature_slime_03", 116, 80, .8, 470, 3800)), depth=.12)
    for i, (hit, start, wood, at) in enumerate([(14, 131, 8, 18), (17, 131, 9, 48), (23, 150, 4, 9)]):
        cue(f"strike/kick/{i}", 225,
            (0, .97, take(f"hit{hit}", start, 118, 1.13, 110, 2450)),
            (0, .87, take(f"wood_hit_{wood:02d}", at, 82, .96, 160, 2300)),
            (1, 1.1, pressure(79 + i*4, 31)),
            (15, .39, take("hit30", 176, 109, .89 + .08*i, 330, 2100)), depth=.14)
    for i, (sheet, start, slam, at) in enumerate([(1, 11, 1, 25), (4, 3, 2, 4), (5, 7, 3, 81)]):
        cue(f"strike/bash/{i}", 236,
            (0, .92, take(f"metal_sheet_{sheet:02d}", start, 102, .82, 190, 3800)),
            (0, .73, take(f"wood_slam_{slam:02d}", at, 108, .84, 135, 3100)),
            (2, 1.09, pressure(75 - i*3, 35)),
            (13, .38, take("metal_slam_01", 73 + 5*i, 135, .84, 150, 1600)))


def surfaces():
    # Small offsets let the weapon speak first. The material stays audible
    # after the initial pressure transient, not louder than it.
    for i in range(2):
        cue(f"surface/flesh/{i}", 174,
            (2, 1, take("hit18" if i else "hit12", 243 if i else 162, 72, 1.04, 200, 2900)),
            (7, .34, take("creature_slime_01" if i else "creature_slime_03", 92 if i else 57, 84, 1.24, 410, 3600)),
            (10, .55, take("punch_thud.wav", 4, 79, .96 + .09*i, 108, 1420)),
            (3, .61, take("wood_hammer_01", 8, 53, .79 + .11*i, 150, 1500)), depth=.10)
        steel = take("metal_hit_01" if i else "hammer_04", 18 if i else 7, 125, .77, 260, 4350)
        cue(f"surface/plate/{i}", 246, (3, .86, steel),
            (4, .51, take("sword_clash.4" if i else "sword_clash.10", 42 if i else 205, 61, .51, 960, 5200)),
            (14, .55, take("wood_hammer_02", 5, 77, .79 + i*.05, 130, 970)),
            (5, .60, ring(steel, 684 if i else 584, 36)),
            (21, .12, take("chain_02", 26 + 42*i, 64, .43, 1650, 5300)), depth=.21)
        cue(f"surface/stone/{i}", 263,
            (1, .97, take("wood_05" if i else "wood_03", 20 if i else 7, 82, .81, 160, 3200)),
            (3, .85, take("stones_01" if i else "stones_02", 51 if i else 316, 105, .72, 380, 4700)),
            (22, .39, take("stones_03", 30 + i*85, 155, 1.08, 900, 5800)),
            (54, .24, take("item_stone_04", 7, 52, .67, 1250, 6700)))
        cue(f"surface/bone/{i}", 175,
            (1, 1, take("wood_hit_06" if i else "wood_hit_03", 14 if i else 11, 58, 1.1, 300, 6000)),
            (3, .70, take("wood_02", 2, 46, 1.25 - i*.31, 310, 3900)),
            (18 + 7*i, .66, take("wood_cracking_04" if i else "wood_cracking_01", 8 if i else 19, 40, .56, 800, 5500)),
            depth=.10)
        cue(f"surface/machine/{i}", 265,
            (1, .98, take("metal_sheet_02" if i else "metal_sheet_05", 13 if i else 7, 109, .81, 210, 5500)),
            (2, .69, ring(steel, 381 + 41*i, 48)),
            (32 + 5*i, .66, take("lock_open_01", 483, 91, .80 + .1*i, 500, 5200)),
            (74, .28, take("tools_04", 410, 70, .84, 280, 2950)))
        cue(f"surface/spectral/{i}", 318,
            (0, .60, take("swish-10", 8, 83, 1.07, 400, 3100)),
            (3, .79, take("swish-11" if i else "swish-12", 0, 71, .44 + .09*i, 310, 3300, True)),
            (6, .51, ring(steel, 481 if i else 598, 67)),
            (21, .42, take("sword.1", 246, 110, .7, 1200, 7700, True)), depth=.31)


def defence():
    for i, (clash, at, hammer, start) in enumerate([(4, 42, 4, 7), (8, 148, 1, 23), (2, 31, 2, 3)]):
        blade = take(f"sword_clash.{clash}", at, 125, .46 + i*.03, 510, 7800)
        knock = take(f"hammer_{hammer:02d}", start, 120, .64 + .05*i, 220, 5900)
        shell = take("metal_sheet_01" if i == 0 else "metal_sheet_02", 11 + i, 115, .72, 160, 4500)
        cue("parry", 369, (0, .82, knock), (1, .98, blade),
            (1, .74, pressure(151 + 12*i, 21)), (3, .79, ring(knock, (841, 903, 803)[i], 79)),
            (16, .28, take("sword.6", 17, 108, .60 + i*.04, 1150, 7100)), depth=.24)
        cue("shield_block", 285, (0, .80, knock), (2, 1, shell),
            (2, .39, ring(knock, (489, 555, 515)[i], 48)),
            (30, .28, take("tools_08", 23, 72, .65 + .12*i, 640, 6100)))
        cue("shield_wood", 230,
            (0, 1, take("wood_hammer_01", 8, 120, .79 + .09*i, 90, 4000)),
            (0, .52, take("wood_hit_06", 12, 80, 1.08 - i*.13, 300, 5900)),
            (6, .38, blade), (19, .29, take("wood_cracking_04", 7, 69, .75, 270, 5200)))
        cue("armor_hit", 216, (0, .92, shell), (0, .8, blade), (8, .54, ring(knock, 687 + 31*i, 33)))
        cue("clash_tap", 126, (0, .75, trim(blade[:ms(46)].copy(), .2, 9)),
            (1, .8, trim(shell[:ms(33)].copy(), .2, 8)),
            (2, .44, ring(knock, 614 + 80*i, 20)), depth=.10, drive=.30)
    cue("impact", 211, (0, .84, take("wood_slam_01", 24, 93, .78, 110, 2250)),
        (0, .74, take("hit14", 136, 98, 1.17, 175, 2000)), (2, 1, pressure(86, 29)))
    cue("graze", 170, (0, .92, take("sword.6", 19, 93, .83, 600, 6700)),
        (0, .58, take("metal_hit_01", 17, 94, 1.06, 410, 4900)), drive=.29)
    cue("parry_clean", 304, (0, .92, take("item_gem_02", 12, 84, .91, 980, 7600)),
        (2, .77, ring(blade, 1392, 51)), (17, .42, ring(knock, 2086, 37)), depth=.26, drive=.36)
    cue("clash", 405, (0, .82, take("metal_hit_01", 17, 105, .91, 210, 6700)),
        (1, .65, pressure(144, 32)), (4, .79, ring(blade, 584, 72)),
        (8, .59, take("sword.5", 213, 220, .60, 830, 5800)),
        (35, .44, take("metal_sheet_03", 72, 201, .87, 270, 4300)), depth=.23)
    cue("shield_crack", 445, (0, .74, take("wood_breaking_01", 36, 272, .77, 210, 5500)),
        (2, .97, pressure(82, 42)), (3, .68, take("metal_sheet_01", 10, 132, .67, 155, 3500)),
        (36, .52, take("wood_breaking_02", 0, 205, .61, 340, 6200)),
        (73, .28, take("metal_falling_02", 142, 180, .65, 950, 6000)), depth=.23)
    cue("guard_bleed", 181, (10, .78, take("wood_cracking_03", 53, 66, .53, 520, 4200)),
        (18, .85, take("spell_fire_02", 6, 139, 1.23, 260, 3500)), drive=.27)
    cue("dodge_break", 328, (0, .78, take("swish-8", 0, 132, .63, 90, 3300, True)),
        (8, .66, take("sword.6", 12, 98, .80, 960, 5900, True)),
        (88, .58, ring(knock, 729, 49)), (112, .28, ring(blade, 1103, 39)), depth=.33)
    cue("opening", 245, (0, .73, take("item_gem_01", 18, 120, 1.05, 460, 5200)),
        (3, .80, ring(knock, 1054, 46)), depth=.28, drive=.28)


def movement():
    # Keep the leading edge late enough to swell with the arm but leave
    # a gap before the hit. The player can still miss entirely.
    for i, (swing, start, edge, at) in enumerate([(10, 51, 6, 15), (11, 37, 1, 261), (13, 56, 4, 167)]):
        air = take(f"swish-{swing}", 0, 95, .96, 260, 6400)
        cue("slash", 206, (start, 1, air),
            (16, .69, take("swish-4", 11, 100, .96 + .045*i, 100, 1800)),
            (39, .28, take(f"sword.{edge}", at, 65, .69, 1300, 7100)), depth=.16, drive=.48)
        cue("heavy_slash", 280,
            (13, 1, take("swish-9" if i != 1 else "swish-8", 7, 139, .72, 100, 2600)),
            (start + 11, .74, take(f"swish-{swing}", 0, 96, .62, 140, 4300)),
            (45, .32, take(f"sword.{edge}", at, 93, .51, 850, 5900)), depth=.20, drive=.47)
        cue("stab", 164, (30, 1, air), (13, .57, take("swish-2", 10, 85, .92, 120, 1600)),
            (16, .51, take("sword.4", 170, 64, .91 + .06*i, 1450, 7200)), drive=.40)
    cue("dodge", 219, (0, 1, take("swish-1", 5, 117, .76, 90, 2400)),
        (9, .36, take("hit06", 284, 139, 1.08, 440, 4900)), drive=.31)
    cue("kick_rush", 163, (0, 1, take("swish-6", 0, 126, 1.05, 100, 2400)),
        (13, .45, take("swish-11", 0, 91, .86, 440, 5400)), drive=.32)
    cue("shield_rush", 218, (0, 1, take("swish-5", 0, 124, .72, 95, 2800)),
        (11, .40, take("chain_02", 7, 112, .64, 870, 5600)), drive=.33)
    cue("charge_rush", 274, (0, .91, take("swish-7", 0, 155, .64, 100, 2400)),
        (45, .57, take("swish-10", 5, 87, .54, 150, 4500)),
        (11, .32, take("metal_sheet_06", 16, 178, .89, 325, 5200)), drive=.36)
    for i, (hit, at) in enumerate([("wood_slam_01", 22), ("metal_slam_01", 68), ("wood_slam_04", 62)]):
        cue("heavy_land", 373, (0, .89, take(hit, at, 158, .88, 90, 2100)),
            (0, .69, take("item_stone_01", 248, 105, .76 + i*.1, 120, 2550)),
            (4, 1, pressure(69 + 4*i, 44)), (14 + i*8, .39, take("stones_03", 34 + i*76, 173, .88, 600, 3900)))
    cue("hammer_floor", 411, (0, .88, take("hammer_04", 7, 86, .62, 200, 4000)),
        (0, .97, take("item_stone_01", 253, 115, .77, 140, 2650)), (2, 1.02, pressure(59, 49)),
        (8, .54, take("stones_01", 50, 168, .74, 410, 3800)),
        (43, .36, take("stones_02", 210, 254, .83, 950, 5700)), depth=.25)
    cue("settle", 303, (0, .7, take("metal_sheet_05", 6, 96, .73, 180, 3900)),
        (13, .5, take("tools_08", 16, 115, .63, 800, 5400)), (50, .26, take("chain_01", 18, 164, .78, 950, 5300)))
    # Low room bloom under a killing stroke. No second transient.
    cue("finish", 467, (14, .77, take("gate_grind.ogg", 127, 376, .89, 78, 1550)),
        (14, .86, take("misc_02", 0, 244, .75, 56, 540)), depth=.38, drive=.25)
    # The original pain file contains two calls, almost 700 ms apart.
    for at, speed in ((17, .84), (712, .91)):
        cue("grunt_pain", 358, (0, 1, take("grunt_pain.mp3", at, 266, speed, 150, 4000)), depth=.12, drive=.33)
    cue("grunt_attack", 386, (0, 1, take("grunt_attack.mp3", 4, 356, .95, 125, 4600)), depth=.12, drive=.31)


def magic():
    # Accents sit behind steel. Spell releases, by contrast, precede the
    # shared, separately triggered impact at the spell's contact frame.
    glass = take("item_gem_02", 12, 78, 1.13, 750, 7800)
    flare = take("spell_fire_06", 0, 162, .98, 170, 4000)
    air = take("swish-3", 4, 120, .65, 90, 2600)
    crack = take("wood_cracking_02", 15, 71, .89, 1050, 6900)
    water = take("potion_pickup.wav", 7, 140, .84, 460, 4900)
    whorl = take("sword.10", 312, 200, .75, 520, 4400, True)
    cue("edge_fire", 213, (9, 1, flare), (18, .33, crack))
    cue("edge_ice", 239, (7, .86, glass), (9, .73, ring(glass, 1544, 43)),
        (27, .41, take("item_stone_03", 86, 87, 1.12, 1200, 7900)))
    cue("edge_shock", 168, (7, 1, crack), (9, .71, take("spell_shock.mp3", 64, 124, 1.41, 350, 5700)),
        (37, .48, trim(glass[:ms(31)].copy(), .25, 7)))
    cue("edge_poison", 196, (11, 1, take("creature_slime_01", 46, 154, 1.25, 270, 4800)), (17, .5, water))
    cue("edge_light", 279, (9, .89, ring(glass, 889, 64)), (23, .51, ring(glass, 1333, 47)), depth=.32)
    cue("edge_dark", 255, (4, 1, air), (17, .56, ring(glass, 309, 44)), depth=.28)
    cue("edge_drain", 273, (8, 1, water[::-1]), (16, .37, whorl), depth=.32)
    cue("ward", 231, (0, 1, ring(glass, 708, 39)), (4, .55, take("swish-11", 3, 80, .74)), depth=.23)
    cue("rune_gather", 239, (0, .69, whorl), (2, 1, air[::-1]), depth=.30, drive=.31)
    cue("spell_impact", 294, (0, 1.1, pressure(83, 37)), (1, .80, take("misc_01", 43, 117, .78)),
        (6, .64, take("metal_sheet_04", 4, 130, .59, 250, 4600)), depth=.34)
    cue("spell_fire", 540, (0, .76, air), (26, .92, take("spell_fire_06", 0, 468, 1, 90, 5800)),
        (52, .56, take("spell_fire_07", 164, 339, .95, 80, 2400)), depth=.28)
    cue("spell_ice", 495, (0, .89, take("spell_ice.ogg", 16, 409, 1, 160, 6000)),
        (32, .49, glass), (48, .49, ring(glass, 1445, 92)), depth=.28)
    cue("spell_shock", 522, (0, .8, crack), (16, .58, take("chain_01", 42, 231, .62, 800, 7100)),
        (38, 1, take("spell_shock.mp3", 45, 530, 1.17, 85, 5000)), depth=.30)
    cue("spell_poison", 467, (0, .72, water), (17, .89, take("creature_slime_02", 26, 288, .83, 130, 4500)),
        (76, .57, take("creature_slime_03", 31, 211, .86, 230, 3850)), depth=.24)
    cue("spell_light", 579, (0, .61, air[::-1]), (18, .73, ring(glass, 666, 125)),
        (92, .52, ring(glass, 1000, 93)), depth=.35)
    cue("spell_dark", 555, (0, .83, air[::-1]), (21, .54, whorl),
        (48, .72, take("gate_grind.ogg", 446, 458, .91, 90, 2100)), (92, .55, ring(glass, 242, 91)), depth=.36)
    cue("super", 496, (0, .62, air), (62, 1, pressure(73, 49)),
        (64, .90, take("metal_slam_01", 80, 206, .93, 115, 3500)),
        (69, .73, ring(glass, 437, 87)), (79, .46, ring(glass, 885, 70)), depth=.31)


def build():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, nargs="+")
    parser.add_argument("--dest", type=Path, default=AUDIO)
    args = parser.parse_args()
    index_sources(args.archives)
    strike_layers()
    surfaces()
    defence()
    movement()
    magic()
    # Keep one lossless import instead of a file per (cue, take). Offsets
    # count stereo frames; no seek, decoder or filter is needed in combat.
    frames = []
    index = {}
    pos = 0
    for name, takes in bank.items():
        index[name] = []
        for x in takes:
            index[name].append([pos, len(x)])
            frames.append(x)
            pos += len(x)
    args.dest.mkdir(exist_ok=True, parents=True)
    sf.write(args.dest / "impacts.wav", np.vstack(frames), RATE, subtype="PCM_16")
    rows = [f'  "{key}": {json.dumps(value)}' for key, value in index.items()]
    (args.dest / "impacts.json").write_text("{\n" + ",\n".join(rows) + "\n}\n", encoding="utf-8")
    print(f"{len(index)} cues, {len(frames)} takes, {pos / RATE:.3f} s, {pos * 4:,} PCM bytes")


if __name__ == "__main__":
    build()
