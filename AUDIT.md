# Chroma audit

The "trust nothing" pass reads each README claim against the code and tries
it on a real Omarchy 4.6 box; where they disagree, the code or the README is
fixed. `./check.sh` covers everything marked *(check.sh)*.

Last pass: 2026-12-18, Chroma 1.3.18. So far it covers root only; the GTK,
Qt and live-repaint side comes next.

## Root (`--with-root`)

- **Opt-in, with the risk in the README.** Root's GTK folders link to
  yours, so root apps follow every switch, light/dark and your GTK
  settings. GTK 3 can load modules named in your `gtk-3.0/settings.ini`, so
  anything that can write as you could get code run as root by the next
  root GTK app.
- **The family script only turns it on when asked.** Before 1.3.18,
  `arm-all-family.sh` passed `--with-root` for everyone, which is how it got
  switched on without anyone choosing it *(check.sh)*.
- **Single commands, terminal only.** Before 1.3.18, install ran its own
  Python script (`bin/chroma-link-root`, in your plugin folder) as root,
  uninstall handed sudo a shell script, and both fell back to pkexec without
  a terminal. Now every root step is one command inside `/root` or `/etc`,
  through sudo, only from a terminal *(check.sh)*.
- **Uninstall puts root back.** Before 1.3.18 it removed the links but never
  restored root's own folders (`*.chroma-prelink`), and it dropped its note
  even when the teardown failed, so leftover links went unrecorded. It
  also ran `chown -R` in your home as root; that's gone.
- **Tested as real root** in a throwaway container (`tests/root-e2e.sh`,
  CI): links made, root's folders kept aside, a second run changes nothing,
  teardown restores them, and without a terminal nothing asks sudo.

## How to check again

1. `./check.sh`
2. `podman run --rm -v "$PWD":/src:ro,Z docker.io/library/archlinux:latest bash /src/tests/root-e2e.sh`
3. With `--with-root`: `sudo bleachbit` follows Catppuccin and Latte.
