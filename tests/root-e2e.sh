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

# The first Chroma's sudo rule, for tester and for someone else.
echo 'other ALL=(root) NOPASSWD: /usr/bin/true' >/etc/sudoers.d/chroma-sync-root; chmod 440 /etc/sudoers.d/chroma-sync-root
as_tester 'root_remove' >/dev/null
is "sudo rule for another account stays" [ -f /etc/sudoers.d/chroma-sync-root ]
echo 'tester ALL=(root) NOPASSWD: /usr/bin/true' >/etc/sudoers.d/chroma-sync-root
as_tester 'root_remove' >/dev/null
is "tester's sudo rule goes" gone /etc/sudoers.d/chroma-sync-root

# A name with a period is plain text, not a pattern. Only the name differs here:
# id answers for an account called te.ter.
rule() { printf '%s\n' "$@" >/etc/sudoers.d/chroma-sync-root; }
dotted='id() { echo te.ter; }; root_remove'
rule 'tester ALL=(root) NOPASSWD: /usr/bin/true'; as_tester "$dotted" >/dev/null
is "te.ter isn't tester: the sudo rule stays" [ -f /etc/sudoers.d/chroma-sync-root ]
rule '# made by install.sh' 'te.ter ALL=(root) NOPASSWD: /usr/bin/true'; as_tester "$dotted" >/dev/null
is "te.ter's own sudo rule goes" gone /etc/sudoers.d/chroma-sync-root
rule 'tester ALL=(root) NOPASSWD: /usr/bin/true' 'other ALL=(root) NOPASSWD: /usr/bin/true'; as_tester root_remove >/dev/null
is "a sudo rule file shared with another account stays" [ -f /etc/sudoers.d/chroma-sync-root ]
rm -f /etc/sudoers.d/chroma-sync-root

rm -f "$fns"
if (( fail )); then echo "root-e2e: FAILED"; exit 1; fi
echo "root-e2e: all good"
