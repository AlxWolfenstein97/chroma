#!/bin/bash
# --with-root's root copies and the uninstaller's teardown as real root: run only
# inside a throwaway container (CI's, or: podman run --rm -v "$PWD":/src:ro,Z
# archlinux bash /src/tests/root-e2e.sh). It adds accounts and writes /root.
# The functions under test are taken from install.sh and uninstall.sh as they
# are.
set -u
if [[ $EUID != 0 ]] || [[ -z ${GITHUB_ACTIONS:-} && ! -e /run/.containerenv && ! -e /.dockerenv ]]; then
  echo "root-e2e: only as root inside a throwaway container" >&2
  exit 2
fi
src=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fail=0
is() {
  local name=$1; shift
  if "$@"; then printf 'ok  %s\n' "$name"; else printf 'FAIL %s\n' "$name"; fail=1; fi
}
isnt() {
  local name=$1; shift
  if ! "$@"; then printf 'ok  %s\n' "$name"; else printf 'FAIL %s\n' "$name"; fail=1; fi
}
same_start() { [ "$(head -c 4000 "$1")" = "$(head -c 4000 "$2")" ]; }

command -v sudo >/dev/null && command -v script >/dev/null \
  || pacman -Sy --noconfirm --needed sudo util-linux >/dev/null 2>&1
id tester >/dev/null 2>&1 || useradd -m tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/tester

pacman -Q python adw-gtk-theme >/dev/null 2>&1 || pacman -Sy --noconfirm --needed python adw-gtk-theme >/dev/null 2>&1
# No systemd in the container: a stand-in systemctl, found first on sudo's
# secure_path, logs each call and runs the service the way systemd would.
cat >/usr/local/bin/systemctl <<'EOF'
#!/bin/sh
echo "$*" >>/run/systemctl-calls
case "$*" in
  "start chroma-root-sync.service")
    exec $(sed -n 's/^ExecStart=//p' /etc/systemd/system/chroma-root-sync.service) ;;
esac
exit 0
EOF
chmod 755 /usr/local/bin/systemctl

# What root had before: its own GTK 3 settings and themes.
rm -rf /root/.config/gtk-3.0* /root/.config/gtk-4.0* /root/.local/share/themes*
mkdir -p /root/.config/gtk-3.0 /root/.local/share/themes
echo mine >/root/.config/gtk-3.0/settings.ini
echo old >/root/.local/share/themes/keep

# Tester's side, as Chroma writes it, plus things root must never take.
B='/* >>> chroma:managed >>> generated from the active Omarchy theme; edits inside this block are overwritten */'
E='/* <<< chroma:managed <<< */'
su tester -c "mkdir -p ~/.config/gtk-3.0 ~/.config/gtk-4.0 ~/.local/share/themes/adw-gtk3-dark-chroma-a/gtk-3.0
printf '[Settings]\ngtk-theme-name=adw-gtk3-dark-chroma-a\ngtk-modules=evil\ngtk-font-name=Adwaita Sans 11\n' >~/.config/gtk-3.0/settings.ini
printf '[Settings]\ngtk-theme-name=adw-gtk3-dark\n' >~/.config/gtk-4.0/settings.ini
printf '%s\n@define-color accent_bg_color #ff8a28;\n@import url(\"file:///tmp/x.css\");\nwindow { background-image: url(\"/tmp/x.png\"); }\n.ok { color: #f2ede6; }\n%s\n' '$B' '$E' >~/.config/gtk-4.0/gtk.css
cp ~/.config/gtk-4.0/gtk.css ~/.local/share/themes/adw-gtk3-dark-chroma-a/gtk-3.0/gtk.css"

fns=$(mktemp)
{
  echo 'note() { echo "note: $*"; }; warn() { echo "warn: $*"; }'
  sed -n '/^elevate() {/,/^}/p;/^root_lib=/p;/^unlink_old_root_one() {/,/^}/p;/^keep_root_own() {/,/^}/p;/^sync_root() {/,/^}/p' "$src/install.sh"
  sed -n '/^unlink_root_one() {/,/^}/p;/^remove_root_copy_one() {/,/^}/p;/^root_teardown() {/,/^}/p' "$src/uninstall.sh"
} >"$fns"
chmod 644 "$fns"
# As tester, in a terminal (sudo only asks in one), with the functions loaded.
as_tester() {
  local body="state=\$HOME/.local/state/omarchy/chroma; mkdir -p \$state; here=$src; need_root=1; source $fns; $1"
  su tester -c "script -qec $(printf %q "bash -c $(printf %q "$body")") /dev/null" 2>&1 \
    | tr -d '\r' | sed 's/\x1b\][^\\]*\\//g'
}

# An older Chroma's links, to be replaced.
mv /root/.config/gtk-3.0 /root/.config/gtk-3.0.chroma-prelink
ln -s /home/tester/.config/gtk-3.0 /root/.config/gtk-3.0

out=$(as_tester 'sync_root && echo SYNCED')
is "sync_root succeeds" grep -q SYNCED <<<"$out" || echo "$out"
is "the checker is root's" [ "$(stat -c '%U %a' /usr/local/lib/chroma/chroma-root-sync)" = "root 755" ]
is "the units are root's" [ "$(stat -c %U /etc/systemd/system/chroma-root-sync.path)" = root ]
is "the path unit watches tester's settings" grep -q 'PathChanged=/home/tester/.config/gtk-3.0/settings.ini' /etc/systemd/system/chroma-root-sync.path
is "the old link is gone" [ ! -L /root/.config/gtk-3.0 ]
is "root's gtk-3.0 is a root folder" [ "$(stat -c %U /root/.config/gtk-3.0)" = root ]
is "root's own gtk-3.0 is kept aside" [ "$(cat /root/.config/gtk-3.0.chroma-prelink/settings.ini)" = mine ]
is "theme name copied" grep -qx 'gtk-theme-name=adw-gtk3-dark-chroma-a' /root/.config/gtk-3.0/settings.ini
isnt "gtk-modules never copied" grep -q 'gtk-modules' /root/.config/gtk-3.0/settings.ini
is "root's theme is built from the system's" \
  same_start /usr/share/themes/adw-gtk3-dark/gtk-3.0/gtk.css /root/.local/share/themes/adw-gtk3-dark-chroma-a/gtk-3.0/gtk.css
is "colors copied" grep -q '@define-color accent_bg_color #ff8a28;' /root/.config/gtk-4.0/gtk.css
copied() { sed -n '/chroma:root-copy >>>/,/chroma:root-copy <<</p' "$@"; }
isnt "imports and images dropped" grep -q 'url' <(copied /root/.config/gtk-4.0/gtk.css /root/.local/share/themes/adw-gtk3-dark-chroma-a/gtk-3.0/gtk.css)
is "the copied block is there" grep -q '.ok { color: #f2ede6; }' <(copied /root/.local/share/themes/adw-gtk3-dark-chroma-a/gtk-3.0/gtk.css)
is "root's own themes stay" [ -f /root/.local/share/themes/keep ]
is "the path unit is turned on" grep -qx 'enable --now chroma-root-sync.path' /run/systemctl-calls
is "the note is written" [ -s /home/tester/.local/state/omarchy/chroma/root-synced ]
is "tester's folders stay tester's" \
  [ "$(stat -c %U /home/tester/.config/gtk-3.0 /home/tester/.local/share/themes | sort -u)" = tester ]
as_tester 'sync_root' >/dev/null
is "a second run changes nothing" [ "$(ls -d /root/.config/gtk-3.0.chroma-prelink* | wc -l)" = 1 ]

# A theme switch: the checker runs again (as the path unit would).
su tester -c "mv ~/.local/share/themes/adw-gtk3-dark-chroma-a ~/.local/share/themes/adw-gtk3-dark-chroma-b; sed -i 's/chroma-a/chroma-b/' ~/.config/gtk-3.0/settings.ini"
/usr/local/lib/chroma/chroma-root-sync tester >/dev/null
is "the switch reaches root" [ -d /root/.local/share/themes/adw-gtk3-dark-chroma-b -a ! -e /root/.local/share/themes/adw-gtk3-dark-chroma-a ]
# A link planted in tester's home is not followed out of it.
su tester -c "rm ~/.config/gtk-4.0/gtk.css; ln -s /etc/shadow ~/.config/gtk-4.0/gtk.css"
/usr/local/lib/chroma/chroma-root-sync tester >/dev/null
isnt "links out of the home are not read" grep -q 'root:' /root/.config/gtk-4.0/gtk.css

out=$(as_tester 'root_teardown; echo "done=$root_done"')
is "teardown finishes" grep -q 'done=1' <<<"$out" || echo "$out"
is "the units are gone" [ ! -e /etc/systemd/system/chroma-root-sync.path -a ! -e /etc/systemd/system/chroma-root-sync.service ]
is "the checker is gone" [ ! -e /usr/local/lib/chroma ]
is "root's own gtk-3.0 is back" \
  [ -d /root/.config/gtk-3.0 -a ! -L /root/.config/gtk-3.0 -a "$(cat /root/.config/gtk-3.0/settings.ini 2>/dev/null)" = mine ]
is "the gtk-4.0 copy is gone" [ ! -e /root/.config/gtk-4.0 ]
is "root's Chroma themes are gone" [ -z "$(ls -d /root/.local/share/themes/*-chroma-* 2>/dev/null)" ]
is "root's own themes stay" [ -f /root/.local/share/themes/keep ]
is "tester's files are untouched" [ -d /home/tester/.config/gtk-3.0 ]

# Without a terminal nothing asks sudo, and the teardown says it didn't finish.
out=$(su tester -c "bash -c 'need_root=1; source $fns; root_teardown; echo done=\$root_done'" </dev/null 2>&1)
is "no terminal: teardown doesn't finish" grep -q 'done=0' <<<"$out"

rm -f "$fns"
if (( fail )); then echo "root-e2e: FAILED"; exit 1; fi
echo "root-e2e: all good"
