"""Chroma shape check: every text-on-surface pair Chroma generates stays
readable (WCAG AA, 4.5:1) in every stock Omarchy theme.

Catppuccin's GTK port is archived and was a full theme fork rather than a
color mapping, so there is no slot-for-slot reference for GTK; this checks
the structure instead. Checked: text on window, list (view), header bar,
sidebar, card, dialog and popover, and the label on destructive, success,
warning and error buttons (4.5:1); the label on accent buttons, which
follows Omarchy's Qt colors (3:1, the bold button-label floor); plus the GTK3 suggested-action button
(Print, Save, OK) in its normal, hover and pressed shades (3:1, the bold
button-label floor). Not checked: the theme's accent and red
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
        floor = chroma.MIN_LABEL_CONTRAST if fg == "accent_fg_color" else chroma.MIN_TEXT_CONTRAST
        if ratio < floor:
            low.append(f"{fg} on {bg} {ratio:.1f}:1")
    # GTK3 suggested-action buttons (Print, Save, OK): adw-gtk3 hardcodes
    # white text and lightens the fill; Chroma's extra CSS must swap in
    # on_accent and fills that keep it readable in every state.
    p = chroma.build_palette(palette)
    css = chroma.gtk_extra_css(p)
    for state, fill in chroma.suggested_shades(p).items():
        if f"background-color: {fill}" not in css:
            low.append(f"suggested-action {state} fill not in CSS")
        ratio = chroma.contrast_ratio(p["on_accent"], fill)
        if ratio < 3.0:
            low.append(f"suggested-action {state} {ratio:.1f}:1")
    if f'button.suggested-action {{ color: {p["on_accent"]};' not in css:
        low.append("suggested-action text not overridden")
    fail |= bool(low)
    print(("FAIL " if low else "ok  ") + f"{theme.name}: " + ("; ".join(low) or f"{len(PAIRS)} text pairs at 4.5:1 or better"))
sys.exit(fail)
