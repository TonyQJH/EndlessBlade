"""Subset one OFL Noto SC variable font from stdin for the native UI."""
from io import BytesIO
from pathlib import Path
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont


ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "assets" / "ui"


def main():
    font = TTFont(BytesIO(sys.stdin.buffer.read()), recalcTimestamp=False)
    source = font["name"].getDebugName(1)
    license_text = (UI / "OFL.txt").read_text(encoding="utf-8")
    if "Noto Serif SC" in source:
        family, weight, filename = "Citadel Serif SC", 650, "citadel-serif-sc.ttf"
        # Carry both the upstream license file notice and the font's name ID 0.
        license_text = ("Copyright 2012 Google Inc. All Rights Reserved.\n"
                        + font["name"].getDebugName(0) + "\n" + license_text.split("\n", 1)[1])
        (UI / "OFL-serif.txt").write_text(license_text, encoding="utf-8")
    elif "Noto Sans SC" in source:
        family, weight, filename = "Citadel UI SC", 500, "citadel-sc.ttf"
    else:
        raise ValueError("Expected Noto Sans SC or Noto Serif SC [wght]")
    chars = set(range(32, 127))
    for script in (ROOT / "src").rglob("*.gd"):
        for line in script.read_text(encoding="utf-8").splitlines():
            if not line.lstrip().startswith("#"):
                chars.update(ord(c) for c in line if ord(c) > 127)
    missing = chars.difference(font.getBestCmap())
    if missing:
        raise ValueError("Unavailable characters: " + "".join(map(chr, sorted(missing))))

    options = subset.Options()
    options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 8, 9, 11, 13, 14]
    builder = subset.Subsetter(options=options)
    builder.populate(unicodes=chars)
    builder.subset(font)
    instantiateVariableFont(font, {"wght": weight}, inplace=True)
    names = {
        1: family, 2: "Regular", 3: family + " Regular",
        4: family + " Regular", 6: family.replace(" SC", "-SC").replace(" ", "") + "-Regular",
        13: license_text,
    }
    for key, name in names.items():
        font["name"].removeNames(nameID=key)
        font["name"].setName(name, key, 3, 1, 0x409)
    font.save(UI / filename)
    print(f"{family}: {len(chars)} code points, OFL 1.1")


if __name__ == "__main__":
    main()
