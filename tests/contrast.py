"""Chroma shape check: every text-on-surface pair Chroma generates stays
readable (WCAG AA, 4.5:1) in every stock Omarchy theme.

Catppuccin's GTK port is archived and was a full theme fork rather than a
color mapping, so there is no slot-for-slot reference for GTK; this checks
the structure instead. Checked: text on window, list (view), header bar,
sidebar, card, dialog and popover, and the label on accent, destructive,
success, warning and error buttons. Not checked: the theme's accent and red
used as text on the window, which are each theme's own colors.

usage: contrast.py <chroma-apply> <omarchy-themes-dir>
"""
import importlib.machinery
import importlib.util
import sys
from pathlib import Path

loader = importlib.machinery.SourceFileLoader("chroma_apply", sys.argv[1])
spec = importlib.util.spec_from_loader("chroma_apply", loader)
chroma = importlib.util.module_from_spec(spec)
loader.exec_module(chroma)

PAIRS = [(f"{n}_fg_color", f"{n}_bg_color") for n in (
    "window", "view", "headerbar", "sidebar", "card", "dialog", "popover",
    "accent", "destructive", "success", "warning", "error")]
fail = 0
for theme in sorted(Path(sys.argv[2]).iterdir()):
    if not (theme / "colors.toml").is_file():
        continue
    palette, _ = chroma.load_theme(theme)
    defines = chroma.gtk4_defines(chroma.build_palette(palette))
    low = []
    for fg, bg in PAIRS:
        ratio = chroma.contrast_ratio(defines[fg], defines[bg])
        if ratio < chroma.MIN_TEXT_CONTRAST:
            low.append(f"{fg} on {bg} {ratio:.1f}:1")
    fail |= bool(low)
    print(("FAIL " if low else "ok  ") + f"{theme.name}: " + ("; ".join(low) or f"{len(PAIRS)} text pairs at 4.5:1 or better"))
sys.exit(fail)
