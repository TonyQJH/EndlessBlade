"""Subset the OFL Noto Sans SC variable font on stdin for the game's UI."""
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
    if "Noto Sans SC" not in font["name"].getDebugName(1):
        raise ValueError("Expected Noto Sans SC [wght]")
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
    instantiateVariableFont(font, {"wght": 500}, inplace=True)
    names = {
        1: "Citadel UI SC", 2: "Regular", 3: "Citadel UI SC Regular",
        4: "Citadel UI SC Regular", 6: "CitadelUI-SC-Regular",
        13: (UI / "OFL.txt").read_text(encoding="utf-8"),
    }
    for key, name in names.items():
        font["name"].removeNames(nameID=key)
        font["name"].setName(name, key, 3, 1, 0x409)
    font.save(UI / "citadel-sc.ttf")
    print(f"Citadel UI SC: {len(chars)} code points, OFL 1.1")


if __name__ == "__main__":
    main()
