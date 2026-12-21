#!/usr/bin/env bash
# The family update notice: opt-in, and it never touches a hook it didn't write.
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export OMA_HOOKS_DIR="$tmp/hooks" XDG_STATE_HOME="$tmp/state" OMA_PLUGINS_DIR="$tmp/plugins"
n="$here/bin/oma-update-notice"; id=test.plugin; hook="$tmp/hooks/post-update.d/$id-update-notice"
fail=0; ok() { printf 'ok  %s\n' "$1"; }; bad() { printf 'FAIL %s\n' "$1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

"$n" --restore $id;                     t "quiet start-up arms nothing without a yes" '[[ ! -e $hook ]]'
"$n" --offer $id </dev/null >/dev/null; t "no terminal, no question, no hook" '[[ ! -e $hook ]]'
"$n" --arm $id;                         t "a yes arms the hook" '[[ -x $hook ]] && grep -q "$id:managed-hook" "$hook"'
rm -f "$hook"; "$n" --restore $id;      t "quiet start-up restores an earlier yes" '[[ -x $hook ]]'
"$n" --offer $id </dev/null >/dev/null; t "an earlier yes isn't asked again" '[[ -x $hook ]]'
"$n" --disarm $id;                      t "disarm takes back our hook and the yes" '[[ ! -e $hook && ! -e $tmp/state/omarchy/oma-update-notice/$id ]]'
"$n" --arm $id; rm -f "$tmp/state/omarchy/oma-update-notice/$id"; "$n" --restore $id
t "a hook from an older version that never asked is taken back" '[[ ! -e $hook ]]'
mkdir -p "${hook%/*}"; echo "mine" >"$hook"
"$n" --arm $id 2>/dev/null;             t "arm leaves someone else's hook alone" '[[ $(<"$hook") == mine ]]'
"$n" --disarm $id;                      t "disarm leaves someone else's hook alone" '[[ $(<"$hook") == mine ]]'
"$n" --restore $id;                     t "restore leaves someone else's hook alone" '[[ $(<"$hook") == mine ]]'
rm -f "$hook"; echo "# $id:managed-hook: says when the family has plugin updates." >"$tmp/target"; ln -s "$tmp/target" "$hook"
"$n" --arm $id 2>/dev/null; "$n" --disarm $id
t "a link in the hook's place is left alone" '[[ -L $hook && -f $tmp/target ]]'
exit $fail
