#!/bin/bash
# --with-root's links and the uninstaller's teardown as real root: run only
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

command -v sudo >/dev/null && command -v script >/dev/null \
  || pacman -Sy --noconfirm --needed sudo util-linux >/dev/null 2>&1
id tester >/dev/null 2>&1 || useradd -m tester
echo 'tester ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/tester

# What root had before: its own GTK 3 settings and themes.
rm -rf /root/.config/gtk-3.0* /root/.config/gtk-4.0* /root/.local/share/themes*
mkdir -p /root/.config/gtk-3.0 /root/.local/share/themes
echo mine >/root/.config/gtk-3.0/settings.ini
echo old >/root/.local/share/themes/keep

fns=$(mktemp)
{
  echo 'note() { echo "note: $*"; }; warn() { echo "warn: $*"; }'
  sed -n '/^elevate() {/,/^}/p;/^link_root_one() {/,/^}/p;/^link_root() {/,/^}/p' "$src/install.sh"
  sed -n '/^unlink_root_one() {/,/^}/p;/^root_teardown() {/,/^}/p' "$src/uninstall.sh"
} >"$fns"
chmod 644 "$fns"
# As tester, in a terminal (sudo only asks in one), with the functions loaded.
as_tester() {
  local body="state=\$HOME/.local/state/omarchy/chroma; here=$src; need_root=1; source $fns; $1"
  su tester -c "script -qec $(printf %q "bash -c $(printf %q "$body")") /dev/null" 2>&1 \
    | tr -d '\r' | sed 's/\x1b\][^\\]*\\//g'
}

out=$(as_tester 'link_root && echo LINKED')
is "link_root succeeds" grep -q LINKED <<<"$out"
is "gtk-3.0 links to tester's" [ "$(readlink /root/.config/gtk-3.0)" = /home/tester/.config/gtk-3.0 ]
is "gtk-4.0 links to tester's" [ "$(readlink /root/.config/gtk-4.0)" = /home/tester/.config/gtk-4.0 ]
is "themes link to tester's" [ "$(readlink /root/.local/share/themes)" = /home/tester/.local/share/themes ]
is "root's own gtk-3.0 is kept aside" [ "$(cat /root/.config/gtk-3.0.chroma-prelink/settings.ini)" = mine ]
is "tester's folders stay tester's" \
  [ "$(stat -c %U /home/tester/.config/gtk-3.0 /home/tester/.local/share/themes | sort -u)" = tester ]
is "the note is written" [ -s /home/tester/.local/state/omarchy/chroma/root-linked ]
as_tester 'link_root' >/dev/null
is "a second run changes nothing" [ "$(ls -d /root/.config/gtk-3.0.chroma-prelink* | wc -l)" = 1 ]

out=$(as_tester 'root_teardown; echo "done=$root_done"')
is "teardown finishes" grep -q 'done=1' <<<"$out"
is "root's own gtk-3.0 is back" \
  [ -d /root/.config/gtk-3.0 -a ! -L /root/.config/gtk-3.0 -a "$(cat /root/.config/gtk-3.0/settings.ini 2>/dev/null)" = mine ]
is "the gtk-4.0 link is gone" [ ! -e /root/.config/gtk-4.0 -a ! -L /root/.config/gtk-4.0 ]
is "root's own themes are back" [ -f /root/.local/share/themes/keep ]
is "tester's files are untouched" [ -d /home/tester/.config/gtk-3.0 ]

# Without a terminal nothing asks sudo, and the teardown says it didn't finish.
out=$(su tester -c "bash -c 'need_root=1; source $fns; root_teardown; echo done=\$root_done'" </dev/null 2>&1)
is "no terminal: teardown doesn't finish" grep -q 'done=0' <<<"$out"

rm -f "$fns"
if (( fail )); then echo "root-e2e: FAILED"; exit 1; fi
echo "root-e2e: all good"
