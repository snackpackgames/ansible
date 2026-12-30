#!/usr/bin/env python3
"""
Build client/assets/fonts/AnsibleSymbols-Regular.ttf: the UI symbols our text fonts lack.

Web builds have no system fonts to fall back on, so a missing glyph shows as an empty box.
Takes the blocks below from Noto Sans Symbols 2, Noto Sans Symbols, Noto Sans Math and Noto
Emoji (all SIL OFL 1.1), in that order of preference, and merges them into one font.

    pip install fonttools==4.69.1 && python scripts/build_symbol_font.py

To add an emoji, put it in EMOJI and run this again.
"""

import os
import tempfile
import urllib.request

from fontTools import merge, subset
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib import instancer

OUT = os.path.join(os.path.dirname(__file__), "../client/assets/fonts/AnsibleSymbols-Regular.ttf")
SOURCE = "https://raw.githubusercontent.com/google/fonts/d50d12f162efc7bde4ce60f64b03949c56c9f317/ofl/"
FONTS = [
    "notosanssymbols2/NotoSansSymbols2-Regular.ttf",
    "notosanssymbols/NotoSansSymbols%5Bwght%5D.ttf",
    "notosansmath/NotoSansMath-Regular.ttf",
    "notoemoji/NotoEmoji%5Bwght%5D.ttf",
]
EMOJI = "🔥🎨🎥"
BLOCKS = [
    (0x2190, 0x21FF),  # arrows
    (0x25A0, 0x25FF),  # geometric shapes
    (0x2600, 0x26FF),  # miscellaneous symbols
    (0x2700, 0x27BF),  # dingbats
    (0x27E6, 0x27EF),  # brackets
    (0x2B00, 0x2BFF),  # more arrows and shapes
]
UPEM = 1000
ASCENT, DESCENT = 700, 150


def main():
    wanted = {c for a, b in BLOCKS for c in range(a, b + 1)} | {ord(c) for c in EMOJI}
    with tempfile.TemporaryDirectory() as tmp:
        parts = []
        for i, name in enumerate(FONTS):
            path = os.path.join(tmp, f"{i}.ttf")
            urllib.request.urlretrieve(SOURCE + name, path)
            font = TTFont(path)
            if "fvar" in font:
                instancer.instantiateVariableFont(font, {"wght": 400}, inplace=True)
            take = wanted & set(font.getBestCmap())
            wanted -= take
            options = subset.Options(layout_features=[], hinting=False, notdef_outline=True, name_IDs=[0, 13, 14])
            options.drop_tables += ["GSUB", "GPOS", "GDEF", "MATH", "STAT", "vhea", "vmtx"]
            subsetter = subset.Subsetter(options)
            subsetter.populate(unicodes=take)
            subsetter.subset(font)
            scale_upem(font, UPEM)
            font.save(path)
            parts.append(path)
            print(f"{name}: {len(take)} glyphs")
        out = merge.Merger().merge(parts)
    names = out["name"]
    names.names = []
    for name_id, text in {
        0: "Copyright 2022 The Noto Project Authors (https://github.com/notofonts/symbols, https://github.com/notofonts/math). Copyright 2013 Google LLC",
        1: "Ansible Symbols", 2: "Regular", 4: "Ansible Symbols Regular", 6: "AnsibleSymbols-Regular",
        13: "This Font Software is licensed under the SIL Open Font License, Version 1.1.",
        14: "https://openfontlicense.org",
    }.items():
        names.setName(text, name_id, 3, 1, 0x409)
    # A line is as tall as its tallest font, fallbacks included: stay shorter than the text fonts
    hhea, os2 = out["hhea"], out["OS/2"]
    hhea.ascent = os2.sTypoAscender = os2.usWinAscent = ASCENT
    hhea.descent = os2.sTypoDescender = -DESCENT
    os2.usWinDescent = DESCENT
    hhea.lineGap = os2.sTypoLineGap = 0
    out["head"].created = out["head"].modified = 0  # same bytes every build
    out.recalcTimestamp = False
    out.save(OUT)
    missing = [c for c in EMOJI if ord(c) in wanted]
    print(f"{os.path.normpath(OUT)}: {os.path.getsize(OUT) / 1024:.0f} KB, {len(out.getBestCmap())} symbols")
    if missing:
        raise SystemExit(f"no source font has {missing}")


if __name__ == "__main__":
    main()
