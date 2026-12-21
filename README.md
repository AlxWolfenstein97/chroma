# Chroma

**Omarchy already themes your terminal, editor, shell and its own Qt apps.
Chroma themes the GTK apps that are left (Papers, GNOME Disks, BleachBit,
LibreOffice's toolbars and anything GTK you install) with your theme's real
colors, every time you switch themes. Open windows repaint on the spot: GTK3
always, GTK4 and libadwaita with SaneAspect's live patch, which Chroma builds
for your Omarchy channel. Apps you run with `sudo` can follow too, if you
opt in. No picker, nothing to set up per app.**

![Chroma on Hackerman: Lutris, Disks, Document Viewer and BleachBit in the theme's colors](preview.png)

## Install

Paste this into a terminal:

```bash
omarchy plugin add https://github.com/AlxWolfenstein97/chroma.git --enable
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/install.sh
```

The second line asks before it hooks Chroma into theme switches. If
`adw-gtk-theme` (the GTK theme Chroma paints over) isn't installed yet, it
offers to install that too. Then it paints your current theme. Add `--yes` to
answer yes to everything.

For GTK apps you run as root (BleachBit, GParted), run this once from a
terminal. It asks for your password:

```bash
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/install.sh --with-root
```

Root apps then follow your theme, like the rest, with no password on later
switches. Root never reads its settings from your folders: a small checker,
installed root-owned, copies your theme name, dark preference, font, icons
and cursor, and Chroma's color rules, into root's own folders on every
switch, on top of the system's own base theme. Anything else, such as GTK's
code modules, images or imports, is dropped, so a file you own can change
colors in root apps and nothing more. Uninstalling removes the checker and
puts root's own folders back.

## Use it

**Switch themes as usual.** That's all. Here's when each kind of app catches
up:

| Apps | When they change |
|------|------------------|
| GTK3 apps (BleachBit, Lutris, LibreOffice's toolbars) | Straight away, windows stay open |
| Root GTK apps, with `--with-root` | Straight away |
| GTK3 apps built on libhandy (GNOME Disks, Document Viewer) | Straight away |
| GTK4 apps (Papers, Calendar, Text Editor, Loupe) | Next time you open them, or straight away with gtk4-live-css (below) |
| Electron apps' light and dark | Straight away |
| Qt apps, browsers, Obsidian, VS Code | Omarchy themes these itself, Chroma stays out of the way |

### Live GTK4 too

Stock GTK4 only reads its colors when an app starts. SaneAspect's
[gtk4-live-css](https://github.com/saneaspect/gtk4-live-css) is a GTK4 that
notices the change and repaints open windows. Chroma builds it for you, from
a terminal:

```bash
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/bin/chroma-gtk4-live on
```

It takes a few minutes on all cores (3½ on a 12-thread desktop), and sudo
asks three times. Updates keep it in step with Omarchy from then on, and if a
new GTK doesn't fit the patch yet, you simply get stock GTK4 until it does.
`chroma-gtk4-live status` shows where it stands, and `chroma-gtk4-live off`
goes back to stock GTK4 (so does uninstalling Chroma). The details are under
How it works.

### Windows modes

Omarchy's window modes (**Appearance > Windows**) work on top of Chroma. In
Glassy mode, GTK apps turn to frosted glass like Omarchy's own apps, root
apps included.

## Turn it off or remove it

| You want to | Do this |
|-------------|---------|
| Remove Chroma completely | `~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/uninstall.sh --yes` |

Removing it puts GTK back the way it was before Chroma, and removes the root
links if you made them (asking for your password).

## Good to know

- **No theme of its own.** The other plugins can keep a different theme than
  your desktop; Chroma always follows it, because GTK apps sit right next to
  Omarchy's own Qt apps, terminal and shell, and should look like one desktop.
  The boot menu and console only change when you pick, so they can differ too.
- **Updating:** `omarchy update` doesn't update plugins; `omarchy plugin
  update` does. So none slips by, the end of `omarchy update` tells you
  (in the terminal and as a notification) when Chroma or my other plugins
  have a newer version. It only looks, from a post-update hook at
  `~/.config/omarchy/hooks/post-update.d/io.github.alxwolfenstein97.chroma-update-notice`.
  `install.sh` asks first (`--yes` counts as yes); the quiet start-up never
  turns it on by itself, and it leaves alone any hook of that name it didn't
  write.
  On its own, after `omarchy update`, Chroma rebuilds the GTK4 live patch
  when your channel's GTK moved; Chroma's code is what `omarchy plugin
  update` brings.
  After updating there's nothing to run: the shell reloads its plugins and
  Chroma picks up from there.
- **A blink during a switch.** Omarchy sets plain Adwaita just before Chroma
  runs, and Chroma replaces it about 0.15 seconds later. Open GTK3 windows can
  show stock gray for that moment.
- **Plain GTK4 apps** that don't use libadwaita get light or dark right, but
  not the theme's accent.
- **Flatpak apps** need permission to read the colors:
  `flatpak override --user --filesystem=xdg-config/gtk-4.0:ro <app>`.
- **Apps that draw their own look** (OBS, Steam, Discord, LibreOffice's page,
  websites) ignore GTK colors. They have their own plugins, listed under
  Siblings.
- **Root apps on Wayland** may need permission to open a window at all
  (`xhost +SI:localuser:root`, and take it back after). That's a desktop
  thing, not something Chroma changes. Start them with plain `sudo`.
  `sudo -E` hands them your Wayland session instead, where root's GTK reads
  root's own settings and looks stock.

If you rarely switch themes, none of the timing above matters: pick one and
you're done.

## Why these plugins exist: no reason left for gray

I spent time on **Archinstall + Hyprland + [Noctalia](https://github.com/noctalia-dev/noctalia-shell) 4.x + Catppuccin** across a whole system. Noctalia's theming engine is excellent, and a lot of this started there. Sitting in that setup while Omarchy 3.x still felt thin on theming, I got the itch to theme *everything*. Most of that Noctalia-era work was manual and locked to one palette anyway. (Noctalia's own palette came along in the end, as the [Noctalia theme](https://github.com/AlxWolfenstein97/omarchy-noctalia-theme).) When Hypr Lua configs got messy and I didn't want to babysit them, I came back to Omarchy with the itch still there.

What actually tipped me into building these was a theme that already looked *good* on stock Omarchy ([Asphalt Legends](https://github.com/AlxWolfenstein97/omarchy-asphalt-legends-theme)). When I started there was a lot of gray left around a theme like that. Omarchy 4.x themes much more of it now (the shell, icons, About's glint, Qt), and fair enough that the core stops somewhere. Some gray was still left, so I asked how far the same `colors.toml` could go. Turns out pretty much everywhere: every app I use follows the theme now, across **every** installed theme, not a one-theme manual setup. That last part is a deliberate nudge, for me and anyone else writing themes, to make more of them, because the desktop can follow further without each theme shipping its own private theming engine.

Omarchy 4 baked agents, skills and docs into the distro, and DHH's tagline moved toward *Beautiful, Fun & Agentic Linux*. With that tooling in place, those Noctalia-era ideas got Omarchy-fied: one plugin per thing, reading the same `colors.toml`, converting where needed, and working across every theme by design.

It does double duty, too, and goes further than my Noctalia setup did: LibreOffice, Steam and the web are themed properly now, and it reaches downstairs to the boot menu and the console. Each plugin follows Catppuccin's own port for its app, and Omarchy ships Catppuccin themes, so pick one and you get whole-system Catppuccin: automatic, live on the desktop, nothing done by hand. Switch to any other Omarchy theme, or one you build, and the desktop follows that instead. Downstairs takes one pick from the menu and your password, since it touches system files, but you never edit a file yourself.

The [plugin marketplace](https://plugins.omarchy.org/) feels a bit like a game workshop, except you're modding the system, not a game. I assumed someone else would fill gaps like these first; contributing anyway has been fun, and a concrete way to learn what "plugins run unsandboxed code" means (bootloader colors teach you "you can touch everything" real quick).

DHH's [Omarchy manual](https://omarchy.org/manual/) puts it this way: "a beautiful system is a motivating system, and productivity has always been downstream from motivation. There's zero bloat here: Just everything I use." This is the color version: zero gray here, just a theme for everything I use. Ryan R. Hughes's "Downstream from Motivation" on the Omarchy community radio sings it better. Gray was never the price of getting work done, "as if function needed ugliness." Now "there's no reason left for gray." Getting there took care and a few traps learned the hard way, and the trade-offs are written down. If they never become official defaults because of those, that's fine: they stay optional. I change themes every three weeks to three months, and for that pace the restart quirks are cheap. Themes work without any of this, and you pick the plugins you want. Making the system feel like *yours* is the point.

**What I didn't cover:** apps that already follow the theme by themselves are left alone, and if something has no color input to feed and no port to lean on, I don't fake it. By now that's a very short list.

Theme authors are free to mention these plugins in their repos, or not. Any theme works with them.

## The Extenders menu

Six of the plugins add an entry under **Appearance > Extenders**, each a
picker with one picture per theme. They keep this order, whichever you
install:

1. **Boot Menu** ([OmaBoot](https://github.com/AlxWolfenstein97/omaboot)),
   for machines that start with Limine.
2. **Console** ([OmaVT](https://github.com/AlxWolfenstein97/omavt)).
3. **OBS Studio** ([OmaOBS](https://github.com/AlxWolfenstein97/omaobs)).
4. **Office** ([OmaOffice](https://github.com/AlxWolfenstein97/omaoffice)).
5. **Game Overlay** ([OmaHud](https://github.com/AlxWolfenstein97/omahud)).
6. **Pointer** ([OmaCursor](https://github.com/AlxWolfenstein97/omacursor)).

Why that order: the first two are downstairs, in the order you meet them when
the machine starts: the boot menu, then the text console. The rest are on the
desktop, by how often people open the app: OBS, then LibreOffice, then games.
The pointer comes last: on Omarchy you mostly drive things from the keyboard,
so you seldom look at it, but when you do it should look right.

Chroma and OmaWeb have no entry: they simply follow every theme switch.

## Siblings

Same idea for other parts of the desktop, one plugin each:
[OmaBoot](https://github.com/AlxWolfenstein97/omaboot) (the Limine boot menu),
[OmaVT](https://github.com/AlxWolfenstein97/omavt) (the text console),
[OmaOBS](https://github.com/AlxWolfenstein97/omaobs) (OBS Studio),
[OmaOffice](https://github.com/AlxWolfenstein97/omaoffice) (LibreOffice),
[OmaHud](https://github.com/AlxWolfenstein97/omahud) (MangoHud),
[OmaCursor](https://github.com/AlxWolfenstein97/omacursor) (the mouse
pointer), [OmaWeb](https://github.com/AlxWolfenstein97/omaweb) (websites),
[OmaSteam](https://github.com/AlxWolfenstein97/omasteam) (Steam) and
[OmaChat](https://github.com/AlxWolfenstein97/omachat) (Discord).
[OmaMenu](https://github.com/AlxWolfenstein97/omamenu) makes long names in the
Omarchy menu scroll. None of them needs another.

<details>
<summary><strong>How it works</strong> (for marketplace review and the curious)</summary>

### On every theme switch

A hook at `~/.config/omarchy/hooks/theme-set.d/chroma` runs `chroma-apply`
(with a time limit) at the end of every `omarchy theme set` and
`omarchy theme refresh`. It's marked `# chroma:managed-hook v1`. A same-named
hook from someone else is backed up to `chroma.pre-chroma.<timestamp>` before
it's replaced, and left alone on uninstall. It reads the active theme's `colors.toml` and writes
the files below. An unchanged palette writes nothing: every file is compared
before it's written.

### What it writes

- **`~/.config/gtk-4.0/gtk.css`:** a block marked `chroma:managed` with
  libadwaita's named colors. Your own CSS in that file is backed up once and
  kept. Omarchy's Glassy mode adds its own `glass.css` import to the same
  file; the two blocks sit side by side and Chroma only ever touches its own.
- **A generated GTK3 theme,** `~/.local/share/themes/<base>-chroma-a` or
  `-b`: a copy of `adw-gtk3` (or stock Adwaita if it's missing) with Chroma's
  colors added. Each palette change writes the copy that isn't in use and
  switches to it, because GTK3 only re-reads a theme when its name changes.
  That's what makes GTK3 live.
- **Three keys in `~/.config/gtk-3.0/settings.ini` and `gtk-4.0/settings.ini`:**
  `gtk-theme-name`, `gtk-application-prefer-dark-theme` and `gtk-font-name`.
  The font is your interface font (GNOME's `font-name`, else the one
  Omarchy gives Qt, Adwaita Sans 11), so X11 and root apps, which read this
  file, match the rest. Other keys stay. Their old values are saved in
  `~/.local/state/omarchy/chroma/state.json` before the first write, so
  removal puts them back; if that save fails, the files aren't touched.
- **Two GNOME settings:** `color-scheme` and `gtk-theme`, with the old values
  saved for removal. Omarchy's own `omarchy-theme-set-gnome` writes plain
  `Adwaita` earlier in the same switch; Chroma replaces it with its own
  theme's name. Apps built on libhandy only re-read when `color-scheme`
  changes, so after a palette change Chroma flips it once and back.
- **Only with `--with-root`:** the checker `/usr/local/lib/chroma/chroma-root-sync`
  (a root-owned copy of `bin/chroma-root-sync`), the system units
  `chroma-root-sync.path`, which watches your `~/.config/gtk-{3,4}.0`
  settings and `gtk.css`, and `chroma-root-sync.service`, which runs the
  checker locked down (no network, read-only system, writes only under
  `/root/.config` and `/root/.local/share`). It writes
  `/root/.config/gtk-{3,4}.0` and `/root/.local/share/themes/*-chroma-[ab]`.
  Set up by single `sudo` commands from a terminal only (never `pkexec`).
  What root had in its gtk folders is kept as `*.chroma-prelink` and put back
  on uninstall; links an older Chroma made are replaced. Root apps draw
  through X11, which only hears about a new theme from an XSETTINGS relay, so
  it also adds [xsettingsd](https://github.com/derat/xsettingsd) (asking
  first) as the user service `chroma-xsettingsd`, fed from
  `~/.config/chroma/xsettingsd.conf` with the GTK3 theme name and font on
  every switch. A Chroma update that changes the checker says so; re-run
  `install.sh --with-root` to install it.
- **Only with `chroma-gtk4-live on`:** gtk4-live-css, and the update hook
  `~/.config/omarchy/hooks/post-update.d/chroma-gtk4-live`. Builds happen in
  `~/.cache/chroma/gtk4-live`.

### Live GTK4, the Omarchy way

`chroma-gtk4-live` runs SaneAspect's own `build.sh`, unchanged, from one exact
commit of his repo that Chroma was checked against (it checks out that commit
and confirms it before running anything), for the gtk4 version your Omarchy
channel ships. Arch's gtk4 recipe, which his script builds from, is pinned
the same way: one checked commit per gtk4 version, and his script only sees a
local copy holding that one. A gtk4 version Chroma hasn't checked yet isn't
built until Chroma is updated. A weekly GitHub job says when his repo moves
or Arch tags a new gtk4; the pins move only after a look at the change.
Only the debug package and link-time optimization are switched off: they
took four fifths of the build time and the package doesn't use them. Root does three single steps from a terminal:
install the build tools, install the package with `pacman -U`, remove the
build tools again.

Why not SaneAspect's repo? Omarchy's channels are snapshots of Arch, and
stable trails Arch by a week or two. His packages are built daily against the
newest Arch, so on stable or rc a new GTK could need parts your channel
doesn't have yet. Built here, it matches what you run, on every channel. A
repo line in `/etc/pacman.conf` wouldn't last either: Omarchy rewrites that
file when you switch channels, and blocks `pacman -Syu`.

After every `omarchy update`, the hook compares your channel's gtk4 with the
installed one. When the channel moved, it builds the patch for the new
version. If that fails, it installs Omarchy's own gtk4 instead, so nothing is
left pinned or holding updates back, and remembers the gtk4 version and
SaneAspect's latest commit. It tries again only when one of them changes.

Surfaces follow Omarchy's own Qt palette (`qtengine.colors.tpl`): window
chrome, header bars, sidebars and dialogs on `dark_background`; lists, text
fields, cards and popovers on `background`. So GTK apps sit beside Folio and
Omarchy's other Qt apps without looking brighter or flipped.

### What it doesn't do

- Icon or cursor themes.
- Qt: Omarchy 4.6's qtengine owns that. Chroma never sets
  `QT_QPA_PLATFORMTHEME`, qt5ct, qt6ct or Kvantum. An old Chroma-written
  `~/.config/environment.d/99-chroma-qt.conf` is removed only if it carries
  Chroma's marker.
- Browsers: Omarchy's `omarchy-theme-set-browser` already sets Chromium's
  theme color policy.
- Anything over the network.
- Close a window you're using. Without gtk4-live-css, a GTK4 app running in
  the background with no window (`--gapplication-service`) would keep the old
  colors for its next window, so Chroma restarts those, and only those. With
  gtk4-live-css nothing is restarted.

### Escape hatch

`chroma-apply --no-gtk-wrapper` (once) or `CHROMA_NO_GTK_WRAPPER=1` (set
before the hook runs) writes plain `~/.config/gtk-3.0/gtk.css` instead of the
generated theme. GTK3 then only changes on the next launch.

### Contrast

Catppuccin's GTK port is archived and was a whole theme of its own, so the
reference for GTK is Omarchy's own Qt colors: GTK and Qt apps should look
alike. `tests/qt_parity.py` reads Omarchy's Qt template and checks, in every
stock theme, that GTK's window, list, card, header bar, sidebar, popover,
accent and status colors land on the same roles.

`tests/contrast.py` checks readability in every stock theme: text on the
window, list, header bar, sidebar, card, dialog and popover, and the label on
destructive, success, warning and error buttons must reach 4.5:1 (WCAG AA).
Labels use the theme's own background or foreground, whichever reads better,
and only fall back to black or white when neither does, as stock libadwaita
does. Accent buttons carry the background, as in Qt, which must reach 3:1,
the floor for bold labels. CI runs both on every push.

### Setup, consent and removal

`omarchy plugin add` only copies the code. The hook changes your Omarchy
config, so `install.sh` asks first; `--yes` answers yes. When the shell
starts, Chroma's service runs `install.sh --quiet` once, with a time limit: it
only restores the hook if you agreed to it and never installs packages.

Chroma also holds the family shortcuts:

```sh
# set up every installed sibling (add --with-root for the root copies above)
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/tools/arm-all-family.sh
# run every installed sibling's uninstall.sh --yes
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/tools/wipe-all-family.sh
```

`uninstall.sh --yes` removes the hook, the generated themes and CSS block,
puts back the settings and GNOME values, removes the root copies and the
relay (with `sudo`), puts stock gtk4 back if `chroma-gtk4-live` was on,
removes `adw-gtk-theme` and `xsettingsd` only if this install pulled them in
and nothing else needs them, then removes the plugin. Without `--yes` it asks about
the package in the terminal. It leaves a small note at
`~/.local/state/omarchy/chroma/uninstalled` that the next install reads and
deletes; `wipe-all-family.sh --purge-tombstones` removes the notes too.

`omarchy plugin disable` stops the shell service only: the hook keeps
theming GTK until you uninstall.

```sh
bash ~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/check.sh
```

### The family's shared code

`tools/omakit.py` is the code the picker plugins (OmaCursor, OmaVT, OmaBoot,
OmaOBS, OmaHud, OmaOffice) have in common: reading `colors.toml`, finding
themes, color math, safe file writes, the Extenders menu rows. Each of them
ships its own copy so it installs alone. Chroma itself doesn't use it; it just
keeps the original. `tools/sync-shared.sh` copies it out from your clones, and
keeps OmaSteam's and OmaChat's `lib/roles.py` equal to OmaWeb's color recipe
(`--check` only reports differences). `tools/app_watch.py` is the weekly
check that an app hasn't added or dropped a color setting (OBS, MangoHud,
Limine, LibreOffice, libadwaita for Chroma, Omarchy's menu for OmaMenu); each
of those plugins carries a copy in `tests/` with its own `app-watch.txt`.

### Credits

- [Noctalia](https://github.com/noctalia-dev/noctalia-shell): the theming
  engine that first made "theme the whole machine" feel reachable. Its
  palette is an Omarchy theme now:
  [omarchy-noctalia-theme](https://github.com/AlxWolfenstein97/omarchy-noctalia-theme).
- [Accord](https://github.com/vonsensey/accord) by vonsensey: showed Omarchy
  themes can drive libadwaita through user CSS, and set the bar for
  merge-safe managed blocks, readable text on accents, and restarts that
  never close a window in use.
- [adw-gtk3](https://github.com/lassekongo83/adw-gtk3): the GTK3 theme Chroma
  paints over.
- [gtk4-live-css](https://github.com/saneaspect/gtk4-live-css) by SaneAspect:
  the GTK4 patch that makes open windows repaint, and the build script that
  makes it. Chroma uses both unchanged and adds the Omarchy part (see Live
  GTK4, the Omarchy way).
- [xsettingsd](https://github.com/derat/xsettingsd): the relay that tells
  open root apps about a theme switch.
- [OMCP](https://github.com/btsouth/omarchy-omcp), the MCP desktop bridge,
  helped build and check the preview.
- [Omarchy](https://omarchy.org/): the theme pipeline, `theme-set` hooks, and
  the qtengine Chroma leaves alone.

</details>

## License

MIT, see [LICENSE](LICENSE).
