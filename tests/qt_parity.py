"""Chroma toolkit check: GTK's colors land where Omarchy puts Qt's, in every
stock Omarchy theme. Reads Omarchy's own qtengine.colors template, so it
follows Omarchy if that changes.

usage: qt_parity.py <chroma-apply> <omarchy-path>
"""
import importlib.machinery
import importlib.util
import re
import sys
from pathlib import Path

loader = importlib.machinery.SourceFileLoader("chroma_apply", sys.argv[1])
spec = importlib.util.spec_from_loader("chroma_apply", loader)
chroma = importlib.util.module_from_spec(spec)
loader.exec_module(chroma)
root = Path(sys.argv[2])

qt, section = {}, None
for line in (root / "default/themed/qtengine.colors.tpl").read_text().splitlines():
    if line.startswith("["):
        section = line.strip()
    elif "=" in line and section:
        key, value = line.split("=", 1)
        found = re.fullmatch(r"\{\{\s*(\w+)_rgb\s*\}\}", value.strip())
        if found:
            qt[(section, key)] = found.group(1)

# GTK color → the Qt role it shows up as.
PAIRS = {
    "window_bg_color": ("[Colors:Window]", "BackgroundNormal"),
    "window_fg_color": ("[Colors:Window]", "ForegroundNormal"),
    "view_bg_color": ("[Colors:View]", "BackgroundNormal"),
    "view_fg_color": ("[Colors:View]", "ForegroundNormal"),
    "card_bg_color": ("[Colors:View]", "BackgroundNormal"),
    "headerbar_bg_color": ("[Colors:Header]", "BackgroundNormal"),
    "sidebar_bg_color": ("[Colors:Complementary]", "BackgroundNormal"),
    "popover_bg_color": ("[Colors:Tooltip]", "BackgroundNormal"),
    "accent_bg_color": ("[Colors:Selection]", "BackgroundNormal"),
    "accent_fg_color": ("[Colors:Selection]", "ForegroundNormal"),
    "destructive_bg_color": ("[Colors:Window]", "ForegroundNegative"),
    "success_bg_color": ("[Colors:Window]", "ForegroundPositive"),
    "warning_bg_color": ("[Colors:Window]", "ForegroundNeutral"),
}
fail = 0
for theme in sorted((root / "themes").iterdir()):
    if not (theme / "colors.toml").is_file():
        continue
    palette, _ = chroma.load_theme(theme)
    p = chroma.build_palette(palette)
    defines = chroma.gtk4_defines(p)
    off = []
    for gtk, where in PAIRS.items():
        role = qt.get(where)
        if role is None:
            off.append(f"{where} no longer a plain role in Omarchy's template")
            continue
        want = palette[role].lower()
        # Below the label floor GTK keeps a readable label instead.
        if gtk == "accent_fg_color" and chroma.contrast_ratio(want, palette["accent"]) < chroma.MIN_LABEL_CONTRAST:
            continue
        if defines[gtk].lower() != want:
            off.append(f"{gtk} {defines[gtk]} (Qt {role} {want})")
    fail |= bool(off)
    print(("FAIL " if off else "ok  ") + f"{theme.name}: " + ("; ".join(off) or f"{len(PAIRS)} roles match Qt"))

# Fonts: apps reading settings.ini (X11, root) get Omarchy's interface font,
# the one qtengine gives Qt, not the terminal font.
import json, os  # noqa: E401,E402
qt_cfg = json.loads((root / "config/qtengine/config.json").read_text())["theme"]["font"]
want = f"{qt_cfg['family']} {qt_cfg['size']}"
os.environ["OMARCHY_PATH"] = str(root)
os.environ["HOME"] = "/nonexistent"
chroma.subprocess.run = lambda *a, **k: (_ for _ in ()).throw(OSError("no gsettings"))
got = chroma.current_font()
print(("ok  " if got == want else "FAIL ") + f"font without gsettings: {got} (Qt {want})")
fail |= got != want
sys.exit(fail)
