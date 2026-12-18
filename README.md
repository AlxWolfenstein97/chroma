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

To theme apps you start with `sudo` or `pkexec` too (like
`sudo bleachbit`), run this once from a terminal. It asks for your password:

```bash
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/install.sh --with-root
```

It's off unless you ask for it, because of what it trades. Root's GTK
folders become links to yours, so root apps open in your theme and your
fonts, with no password on later switches. It also adds
[xsettingsd](https://github.com/derat/xsettingsd), a tiny settings relay
(it asks first). Root apps draw through X11, and X11 apps only hear about a
new theme from a relay like that, so with it an open `sudo bleachbit`
repaints on a switch like everything else. But GTK 3 can load code modules named in
`~/.config/gtk-3.0/settings.ini`, and that file is yours. So anything that
can write files as you could get code run as root the next time you open a
root GTK app. If that worries you more than stock-looking root apps, leave
it off. `uninstall.sh` takes the links and the relay out and puts root's
own folders back.

## Use it

**Switch themes as usual.** That's all. Here's when each kind of app catches
up:

| Apps | When they change |
|------|------------------|
| GTK3 apps (BleachBit, Lutris, LibreOffice's toolbars) | Straight away, windows stay open |
| Root apps (`sudo bleachbit`, with `--with-root`) | Straight away |
| GTK3 apps built on libhandy (GNOME Disks, Document Viewer) | Straight away |
| GTK4 apps (Papers, Calendar, Text Editor, Loupe) | Next time you open them, or straight away with gtk4-live-css (below) |
| Electron apps' light and dark | Straight away |
| Qt apps, browsers, Obsidian, VS Code | Omarchy themes these itself, Chroma stays out of the way |

### Live GTK4 too

Stock GTK4 only reads its colors when an app starts. SaneAspect's
[gtk4-live-css](https://github.com/saneaspect/gtk4-live-css) is a GTK4 that
notices the change and repaints open windows. Chroma builds it on your
machine, for the gtk4 your Omarchy channel ships, from a terminal:

```bash
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/bin/chroma-gtk4-live on
```

That's SaneAspect's own build script, pinned to your channel's version. It
takes a few minutes on all cores (3½ on a 12-thread desktop), and sudo asks
three times: to add the build tools, to swap in the package, and to remove the
build tools again. After that, an `omarchy update` that moves gtk4 rebuilds it
by itself. `chroma-gtk4-live off` goes back to stock gtk4, and so does
uninstalling Chroma.

Why not SaneAspect's repo? Omarchy's channels are snapshots of Arch, and
stable trails Arch by a week or two. His packages are built daily against the
newest Arch, so on stable or rc the next GTK release could need parts your
channel doesn't have yet. Built here, it always matches what you run. (Adding
his repo to `/etc/pacman.conf` by hand doesn't last either: Omarchy rewrites
that file when you switch channels, and blocks `pacman -Syu`.)

If SaneAspect's patch doesn't fit a new GTK yet, Chroma steps aside: you get
Omarchy's own gtk4, and only the live repaint is gone (apps pick up a theme
when you reopen them, like stock). The next update that brings a new gtk4 or
a new patch tries again, and live repaint comes back by itself.
`chroma-gtk4-live status` says what it's waiting for.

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

- **A blink during a switch.** Omarchy sets plain Adwaita just before Chroma
  runs, and Chroma replaces it about 0.15 seconds later. Open GTK3 windows can
  show stock gray for that moment.
- **Open apps started with `sudo`** (GTK3 ones) keep the old colors until you
  start them again. GTK4 ones follow live with gtk4-live-css.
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

I spent time on **Archinstall + Hyprland + [Noctalia](https://github.com/noctalia-dev/noctalia-shell) 4.x + Catppuccin** across a whole system. Their theming engine was, and still is, excellent, credit where it's due. Sitting in that setup while Omarchy 3.x still felt thin on theming, I got the itch to theme *everything*. Most of that Noctalia-era work was manual and locked to one palette anyway. (Noctalia's own palette came along in the end, as the [Noctalia theme](https://github.com/AlxWolfenstein97/omarchy-noctalia-theme).) When Hypr Lua configs got messy and I didn't want to babysit them, I came back to Omarchy with the itch still there.

What actually tipped me into building these was a theme that already looked *good* on stock Omarchy ([Asphalt Legends](https://github.com/AlxWolfenstein97/omarchy-asphalt-legends-theme) and friends). When I started there was a lot of gray left around a theme like that. Omarchy 4.x themes much more of it now (the shell, icons, About's glint, Qt), and fair enough that the core stops somewhere. Some gray was still left, so I asked how far the same `colors.toml` could go. Turns out pretty much everywhere: every app I use follows the theme now, across **every** installed theme, not a one-theme manual setup. That last part is a deliberate nudge, for me and anyone else writing themes, to make more of them, because the desktop can follow further without each theme shipping its own private theming engine.

Omarchy 4 baked agents, skills and docs into the distro, and DHH's tagline moved toward *Beautiful, Fun & Agentic Linux*. With that tooling in place, those Noctalia-era ideas got Omarchy-fied: one plugin per thing, reading the same `colors.toml`, converting where needed, and working across every theme by design.

The [plugin marketplace](https://plugins.omarchy.org/) feels a bit like a game workshop, except you're modding the system, not a game. I assumed someone else would fill gaps like these first; contributing anyway has been fun, and a concrete way to learn what "plugins run unsandboxed code" means (bootloader colors teach you "you can touch everything" real quick).

DHH's [Omarchy manual](https://omarchy.org/manual/) puts it this way: "a beautiful system is a motivating system, and productivity has always been downstream from motivation. There's zero bloat here: Just everything I use." This is the color version: zero gray here, just a theme for everything I use. Ryan R. Hughes's "Downstream from Motivation" on the Omarchy community radio sings it better. Gray was never the price of getting work done, "as if function needed ugliness." Now "there's no reason left for gray." Getting there took care and a few traps learned the hard way, and the trade-offs are written down. If they never become official defaults because of those, that's fine: they stay optional. I change themes every three weeks to three months, and for that pace the restart quirks are cheap. Themes work without any of this, and you pick the plugins you want. Making the system feel like *yours* is the point.

**What I didn't cover:** when someone else already themes an app well, I point you to them (see [Siblings](#siblings)) instead of redoing it. If something has no color input to feed and no port to lean on, I don't fake it. By now that's a very short list.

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

Chroma covers GTK as a whole. The others each cover one app, with an
Appearance picker to preview it in every theme:
[OmaOBS](https://github.com/AlxWolfenstein97/omaobs) (OBS Studio),
[OmaCursor](https://github.com/AlxWolfenstein97/omacursor) (the mouse pointer),
[OmaBoot](https://github.com/AlxWolfenstein97/omaboot) (the Limine boot menu),
[OmaVT](https://github.com/AlxWolfenstein97/omavt) (the text console),
[OmaHud](https://github.com/AlxWolfenstein97/omahud) (MangoHud) and
[OmaOffice](https://github.com/AlxWolfenstein97/omaoffice) (LibreOffice's page).
[OmaWeb](https://github.com/AlxWolfenstein97/omaweb) themes websites, and
[OmaMenu](https://github.com/AlxWolfenstein97/omamenu) adds a menu to the bar.
None of them needs another.

Other people's plugins that already do the job, gladly:

- [Omacord](https://github.com/ASwenia/omacord): Vesktop / Vencord Discord
  follows Omarchy themes live.
- [Steam Theme Sync](https://github.com/Lik1ch/omarchy-steam-theme-sync): the
  Steam client follows Omarchy themes live.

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
  Other keys stay. Their old values are saved in
  `~/.local/state/omarchy/chroma/state.json` before the first write, so
  removal puts them back; if that save fails, the files aren't touched.
- **Two GNOME settings:** `color-scheme` and `gtk-theme`, with the old values
  saved for removal. Omarchy's own `omarchy-theme-set-gnome` writes plain
  `Adwaita` earlier in the same switch; Chroma replaces it with its own
  theme's name. Apps built on libhandy only re-read when `color-scheme`
  changes, so after a palette change Chroma flips it once and back.
- **Only with `--with-root`:** links from `/root/.config/gtk-3.0`,
  `/root/.config/gtk-4.0` and `/root/.local/share/themes` to yours, made by
  single `sudo` commands inside `/root`, from a terminal only (never
  `pkexec`, never a script). What root had there is kept as
  `*.chroma-prelink` and put back on uninstall.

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

`tests/contrast.py` checks every stock Omarchy theme: text on the window,
list, header bar, sidebar, card, dialog and popover, and the label on accent,
destructive, success, warning and error buttons must all reach 4.5:1 (WCAG
AA). Labels use the theme's own background or foreground, whichever reads
better, and only fall back to black or white when neither reaches 4.5:1, as
stock libadwaita does. Catppuccin's GTK port is archived and was a whole
theme of its own, so there's nothing color-for-color to compare against. CI
runs it on every push.

### Setup, consent and removal

`omarchy plugin add` only copies the code. The hook changes your Omarchy
config, so `install.sh` asks first; `--yes` answers yes. When the shell
starts, Chroma's service runs `install.sh --quiet` once, with a time limit: it
only restores the hook if you agreed to it and never installs packages.

Chroma also holds the family shortcuts:

```sh
# set up every installed sibling (add --with-root for the root links above)
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/tools/arm-all-family.sh
# run every installed sibling's uninstall.sh --yes
~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/tools/wipe-all-family.sh
```

`uninstall.sh --yes` removes the hook, the generated themes and CSS block,
puts back the settings and GNOME values, removes the root links (with
`sudo`), removes `adw-gtk-theme` only if this install pulled it in and
nothing else needs it, then removes the plugin. Without `--yes` it asks about
the package in the terminal. It leaves a small note at
`~/.local/state/omarchy/chroma/uninstalled` that the next install reads and
deletes; `wipe-all-family.sh --purge-tombstones` removes the notes too.

`omarchy plugin disable` stops the shell service only: the hook keeps
theming GTK until you uninstall.

```sh
bash ~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/check.sh
```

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
  makes it. Chroma doesn't change either. What it adds is the Omarchy part:
  it builds for the gtk4 your channel ships instead of the newest Arch,
  rebuilds from an update hook instead of an extra repo in `pacman.conf`
  (Omarchy rewrites that file), installs with `pacman -U` instead of the
  `pacman -Syu` Omarchy blocks, and steps aside to stock gtk4 when the patch
  doesn't fit yet.
- [xsettingsd](https://github.com/derat/xsettingsd): the relay that tells
  open root apps about a theme switch.
- [OMCP](https://github.com/btsouth/omarchy-omcp), the MCP desktop bridge,
  helped build and check the preview.
- [Omarchy](https://omarchy.org/): the theme pipeline, `theme-set` hooks, and
  the qtengine Chroma leaves alone.

</details>

## License

MIT, see [LICENSE](LICENSE).
