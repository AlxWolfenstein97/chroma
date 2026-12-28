#!/bin/bash
# Taking out what Chroma up to 1.3.38 set up for root apps, as real root: run only
# inside a throwaway container (CI's, or: podman run --rm -v "$PWD":/src:ro,Z
# archlinux bash /src/tests/root-e2e.sh). It adds accounts and writes /root.
# The functions under test are install.sh's own elevate and
# bin/chroma-root-remove.sh as they are.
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

command -v sudo >/dev/null && command -v script >/dev/null \
  || pacman -Sy --noconfirm --needed sudo util-linux >/dev/null 2>&1
id tester >/dev/null 2>&1 || useradd -m tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/tester

# No systemd in the container: a stand-in systemctl, found first on sudo's
# secure_path, logs each call.
cat >/usr/local/bin/systemctl <<'EOF'
#!/bin/sh
echo "$*" >>/run/systemctl-calls
exit 0
EOF
chmod 755 /usr/local/bin/systemctl

state=/home/tester/.local/state/omarchy/chroma
gone() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
# What root had before (its own GTK 3 settings and a theme), then what Chroma
# 1.3.38 put there.
copies() {
  rm -rf /root/.config/gtk-3.0* /root/.config/gtk-4.0* /root/.local/share/themes* /usr/local/lib/chroma
  mkdir -p /root/.config/gtk-3.0.chroma-prelink /root/.config/gtk-3.0 /root/.config/gtk-4.0 \
    /root/.local/share/themes/adw-gtk3-dark-chroma-a/gtk-3.0 /usr/local/lib/chroma
  echo mine >/root/.config/gtk-3.0.chroma-prelink/settings.ini
  echo copy | tee /root/.config/gtk-3.0/settings.ini >/root/.config/gtk-4.0/gtk.css
  touch /root/.config/gtk-3.0/.chroma-root-sync /root/.config/gtk-4.0/.chroma-root-sync
  echo old >/root/.local/share/themes/keep
  echo x >/usr/local/lib/chroma/chroma-root-sync
  printf '# chroma:managed\n[Path]\nPathChanged=/home/tester/.config/gtk-3.0/settings.ini\n' >/etc/systemd/system/chroma-root-sync.path
  echo '# chroma:managed' >/etc/systemd/system/chroma-root-sync.service
  su tester -c "mkdir -p $state; echo x >$state/root-synced"
}
su tester -c "mkdir -p ~/.config/gtk-3.0 ~/.local/share/themes; echo tester >~/.config/gtk-3.0/settings.ini"

fns=$(mktemp)
{
  echo 'note() { echo "note: $*"; }; warn() { echo "warn: $*"; }'
  echo "state=$state"
  sed -n '/^elevate() {/,/^}/p' "$src/install.sh"
  cat "$src/bin/chroma-root-remove.sh"
} >"$fns"
chmod 644 "$fns"
# As tester, in a terminal (sudo only asks in one), with the functions loaded.
as_tester() {
  local body="source $fns; $1"
  su tester -c "script -qec $(printf %q "bash -c $(printf %q "$body")") /dev/null" 2>&1 \
    | tr -d '\r' | sed 's/\x1b\][^\\]*\\//g'
}

copies
# Without a terminal nothing asks sudo, and nothing is touched.
out=$(su tester -c "bash -c 'source $fns; root_left && echo LEFT; root_remove || echo UNFINISHED'" </dev/null 2>&1)
is "leftovers are noticed" grep -q LEFT <<<"$out"
is "no terminal: it doesn't finish" grep -q UNFINISHED <<<"$out"
is "no terminal: the note stays, for next time" [ -f $state/root-synced ]
is "no terminal: root's folders are untouched" [ -e /root/.config/gtk-4.0/gtk.css ]

out=$(as_tester 'root_remove && echo REMOVED; root_left || echo CLEAN')
is "copies: removal finishes" grep -q REMOVED <<<"$out" || echo "$out"
is "copies: nothing left to notice" grep -q CLEAN <<<"$out"
is "copies: the path unit is turned off" grep -qx 'disable --now chroma-root-sync.path' /run/systemctl-calls
is "copies: the path unit is gone" gone /etc/systemd/system/chroma-root-sync.path
is "copies: the service is gone" gone /etc/systemd/system/chroma-root-sync.service
is "copies: the checker is gone" gone /usr/local/lib/chroma
is "copies: root's own gtk-3.0 is back" [ "$(cat /root/.config/gtk-3.0/settings.ini 2>/dev/null)" = mine ]
is "copies: the gtk-4.0 copy is gone" gone /root/.config/gtk-4.0
is "copies: root's Chroma theme is gone" gone /root/.local/share/themes/adw-gtk3-dark-chroma-a
is "copies: root's own themes stay" [ -f /root/.local/share/themes/keep ]

# Folders Chroma didn't mark stay, and a second run changes nothing.
as_tester 'root_remove' >/dev/null
is "again: root's own gtk-3.0 stays" [ "$(cat /root/.config/gtk-3.0/settings.ini 2>/dev/null)" = mine ]

# Links from before 1.3.36, and one that isn't ours.
mv /root/.config/gtk-3.0 /root/.config/gtk-3.0.chroma-prelink
ln -s /home/tester/.config/gtk-3.0 /root/.config/gtk-3.0
ln -s /opt/elsewhere /root/.config/gtk-4.0
su tester -c "touch $state/root-linked"
out=$(as_tester 'root_remove && echo REMOVED; root_left || echo CLEAN')
is "links: removal finishes" grep -q REMOVED <<<"$out" || echo "$out"
is "links: nothing left to notice" grep -q CLEAN <<<"$out"
is "links: root's own gtk-3.0 is back, a folder" \
  [ ! -L /root/.config/gtk-3.0 -a "$(cat /root/.config/gtk-3.0/settings.ini 2>/dev/null)" = mine ]
is "links: one that isn't into tester's home stays" [ "$(readlink /root/.config/gtk-4.0)" = /opt/elsewhere ]
is "tester's own settings are untouched" [ "$(cat /home/tester/.config/gtk-3.0/settings.ini)" = tester ]

rm -f "$fns"
if (( fail )); then echo "root-e2e: FAILED"; exit 1; fi
echo "root-e2e: all good"
