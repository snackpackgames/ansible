# Bundled Typography Licenses (SIL Open Font License 1.1)

All five font families bundled under `client/assets/fonts/` are open-source fonts from Google Fonts released under the **SIL Open Font License, Version 1.1 (OFL-1.1)**:

1. **Rye** (`Rye-Regular.ttf`) — Copyright (c) 2012 Nicole Fally (SIL OFL 1.1)
2. **Zilla Slab** (`ZillaSlab-SemiBold.ttf`, `ZillaSlab-Bold.ttf`) — Copyright (c) 2017 Mozilla Foundation / Typotheque (SIL OFL 1.1)
3. **Atkinson Hyperlegible Next** (`AtkinsonHyperlegibleNext-Variable.ttf`) — Copyright (c) 2024 Braille Institute of America, Inc. (SIL OFL 1.1)
4. **IBM Plex Mono** (`IBMPlexMono-Medium.ttf`, `IBMPlexMono-SemiBold.ttf`) — Copyright (c) 2017 IBM Corp. (SIL OFL 1.1)
5. **Ansible Symbols** (`AnsibleSymbols-Regular.ttf`) — UI symbols and a few emoji taken from Noto Sans Symbols 2, Noto Sans Symbols, Noto Sans Math (Copyright 2022 The Noto Project Authors) and Noto Emoji (Copyright 2013 Google LLC) (SIL OFL 1.1). Built by `scripts/build_symbol_font.py`; the fallback for every other font, since web builds have no system fonts

## Godot 4 Rendering Policy

- **Dynamic DPI-aware 2D rasterization** (`multichannel_signed_distance_field = false`): `ZillaSlab`, `AtkinsonHyperlegibleNext`, and `IBMPlexMono` for crisp hinting across standard 2D UI Controls (preserving `FontFile.fallbacks` slots for future CJK/Cyrillic fonts).
- **MSDF** (`multichannel_signed_distance_field = true`): enabled strictly for ceremonial woodblock banners (`Rye-Regular.ttf`) and animated/scaled floating combat popups (`AccessibilitySettings.get_combat_popup_msdf_font()`).
