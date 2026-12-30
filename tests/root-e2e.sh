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
  touch /root/.local/share/themes/adw-gtk3-dark-chroma-a/.chroma-root-sync
  echo x >/usr/local/lib/chroma/chroma-root-sync
  printf '# chroma:managed\n[Path]\nPathChanged=/home/%s/.config/gtk-3.0/settings.ini\n' "${1:-tester}" >/etc/systemd/system/chroma-root-sync.path
  printf '# chroma:managed\n[Service]\nExecStart=/usr/local/lib/chroma/chroma-root-sync %s\n' "${2:-${1:-tester}}" >/etc/systemd/system/chroma-root-sync.service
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

# Someone else's setup. A stale note in tester's home (their own setup was
# replaced) must not take it out: only tester's note and links go.
everything() { find /root/.config /root/.local/share/themes /usr/local/lib/chroma /etc/systemd/system/chroma-root-sync.* \
  -printf '%p %y %l\n' | sort; }
rm -rf /root/.config/gtk-4.0; copies other
ln -s /home/tester/.config/qt6ct /root/.config/qt6ct
: >/run/systemctl-calls; before=$(everything | grep -v qt6ct)
out=$(as_tester 'root_remove && echo REMOVED; root_left || echo CLEAN')
is "another account's: finishes for tester" grep -q REMOVED <<<"$out" || echo "$out"
is "another account's: says so" grep -q 'another account' <<<"$out"
is "another account's: tester isn't paused any more" grep -q CLEAN <<<"$out"
is "another account's: units, checker, copies and themes all stay" [ "$(everything)" = "$before" ]
is "another account's: tester's own link is gone" gone /root/.config/qt6ct
isnt "another account's: its unit isn't turned off" grep -q disable /run/systemctl-calls
# An account whose name only starts the same is someone else too.
copies tester2; before=$(everything)
as_tester 'root_remove' >/dev/null
is "tester2 isn't tester: all stays" [ "$(everything)" = "$before" ]

# Units that disagree: nothing goes, and it stays unfinished.
copies tester other; before=$(everything)
out=$(as_tester 'root_remove || echo UNFINISHED')
is "units that disagree: unfinished" grep -q UNFINISHED <<<"$out"
is "units that disagree: nothing is removed" [ "$(everything)" = "$before" ]
is "units that disagree: the note stays" [ -f $state/root-synced ]

# No units: nothing says whose the copies are.
copies; rm -f /etc/systemd/system/chroma-root-sync.*; before=$(everything 2>/dev/null)
out=$(as_tester 'root_remove && echo REMOVED; root_left || echo CLEAN')
is "no units: finishes" grep -q CLEAN <<<"$out" || echo "$out"
is "no units: names what it left" grep -q 'left /usr/local/lib/chroma alone' <<<"$out"
is "no units: the copies stay" [ "$(everything 2>/dev/null)" = "$before" ]

# No Chroma ever wrote this sudo rule (older clean-ups only looked for it).
echo 'tester ALL=(root) NOPASSWD: /usr/bin/true' >/etc/sudoers.d/chroma-sync-root
copies; as_tester root_remove >/dev/null
is "a sudo rule is never touched" [ -f /etc/sudoers.d/chroma-sync-root ]
rm -f /etc/sudoers.d/chroma-sync-root

# Only Chroma's own files go: what root apps or an admin put next to them stays.
rm -rf /root/.config/gtk-*; copies
echo mine >/root/.config/gtk-4.0/bookmarks; echo mine >/usr/local/lib/chroma/other
out=$(as_tester 'root_remove && echo REMOVED')
is "extra files: removal finishes" grep -q REMOVED <<<"$out" || echo "$out"
is "extra files: root's stay, Chroma's go" [ "$(ls -A /root/.config/gtk-4.0)" = bookmarks ]
is "extra files: the ones beside the checker stay, it goes" [ "$(ls -A /usr/local/lib/chroma)" = other ]
rm -rf /usr/local/lib/chroma /root/.config/gtk-4.0

# A unit somebody else wrote under that name isn't Chroma's to remove.
copies; sed -i 1d /etc/systemd/system/chroma-root-sync.service; before=$(everything)
as_tester root_remove >/dev/null
is "a unit without Chroma's mark: nothing is removed" [ "$(everything)" = "$before" ]

# An interrupted upgrade: old links and new units together, with the mark and
# files of the same names at the far end of the links. Nothing there may go.
mine=/home/tester/.config/gtk-4.0; far=/home/tester/.local/share/themes/x-chroma-a
su tester -c "mkdir -p $mine $far; touch $mine/.chroma-root-sync $far/.chroma-root-sync; echo keep | tee $mine/gtk.css $mine/settings.ini >$far/keep"
homefiles() { find $mine $far -printf '%p %s\n' | sort; }
copies; rm -rf /root/.config/gtk-4.0 /root/.local/share/themes
ln -s $mine /root/.config/gtk-4.0; ln -s /home/tester/.local/share/themes /root/.local/share/themes
before=$(homefiles); out=$(as_tester 'root_remove && echo REMOVED')
is "links with new units: finishes" grep -q REMOVED <<<"$out" || echo "$out"
is "links with new units: files at the far end stay" [ "$(homefiles)" = "$before" ]
is "links with new units: the links are gone" gone /root/.config/gtk-4.0
is "links with new units: the themes link too" gone /root/.local/share/themes
# A link that isn't into tester's home stays, and isn't followed either.
mkdir -p /opt/far; touch /opt/far/.chroma-root-sync; echo keep >/opt/far/gtk.css
copies; rm -rf /root/.config/gtk-4.0; ln -s /opt/far /root/.config/gtk-4.0
as_tester root_remove >/dev/null
is "a link elsewhere is neither followed nor removed" [ -L /root/.config/gtk-4.0 -a -f /opt/far/gtk.css ]
rm -f /root/.config/gtk-4.0
# The folder above being a link, or a copy others can write to: same.
copies; mv /root/.config /root/.config.real; mkdir -p /home/tester/fake; cp -r /root/.config.real/. /home/tester/fake/; ln -s /home/tester/fake /root/.config
as_tester root_remove >/dev/null
is "a linked .config isn't followed" [ -f /home/tester/fake/gtk-4.0/gtk.css ]
rm -f /root/.config; mv /root/.config.real /root/.config
copies; chown tester /root/.config/gtk-4.0; as_tester root_remove >/dev/null
is "a copy that isn't root's stays" [ -f /root/.config/gtk-4.0/gtk.css ]
rm -rf /root/.config/gtk-4.0

rm -f "$fns"
if (( fail )); then echo "root-e2e: FAILED"; exit 1; fi
echo "root-e2e: all good"
