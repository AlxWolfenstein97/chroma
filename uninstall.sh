#!/bin/bash
# Full clean-slate: revert GTK CSS + gsettings, remove theme-set hook,
# hypr leftovers, root symlinks, state. Root teardown + optional adw-gtk drop
# in this TTY (or best-effort on --yes). Prompts stay in this TTY.
set -euo pipefail

assume_yes=0
for arg in "$@"; do
  case $arg in --yes|-y) assume_yes=1 ;; esac
done

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"$here/bin/oma-update-notice" --disarm io.github.alxwolfenstein97.chroma >/dev/null 2>&1 || true
plugin_id="io.github.alxwolfenstein97.chroma"
state="$HOME/.local/state/omarchy/chroma"

note() { printf 'chroma: %s\n' "$1"; }

# A theme-set hook is ours only when it carries our marker (or the signature of
# a pre-marker release). Same-named files from other projects are left alone.
hook_is_ours() {
  local f="$1"
  [[ -f $f ]] || return 1
  grep -qF 'chroma:managed-hook' "$f" 2>/dev/null && return 0
  grep -qE 'CHROMA_PLUGIN_DIR|chroma-apply' "$f" 2>/dev/null
}
warn() { printf 'chroma: %s\n' "$1" >&2; }

# Root, one system command at a time, and only from a terminal where sudo can
# ask: sudo finds each command on its own secure_path. Never a script, never
# pkexec (it would ask through a dialog with nobody at the terminal).
elevate() {
  [[ -t 0 ]] || return 126
  command -v sudo >/dev/null 2>&1 || return 127
  command sudo -- "$@"
}

try_pkg_drop() {
  # Best-effort: drop packages we may have pulled. If something else still
  # needs them, pacman refuses and we leave them — that is fine.
  local pkg
  for pkg in "$@"; do
    pacman -Q "$pkg" &>/dev/null || continue
    if command -v omarchy >/dev/null 2>&1 && omarchy pkg drop "$pkg"; then
      note "dropped $pkg"
    else
      note "kept $pkg (still required elsewhere or drop failed — fine)"
    fi
  done
}

ask_pkg_drop() {
  # Interactive — prompts in this terminal (this TTY).
  local -a have=()
  local pkg a req
  for pkg in "$@"; do
    pacman -Q "$pkg" &>/dev/null && have+=("$pkg")
  done
  ((${#have[@]})) || return 0
  note "optional package drops — n / Enter keeps; pacman may refuse if still required"
  for pkg in "${have[@]}"; do
    case $pkg in
      python-pillow)
        note "python-pillow — Appearance carousel mockups (shared); Lutris needs it too"
        req=$(pacman -Qi python-pillow 2>/dev/null | awk -F': ' '/^Required By/{print $2}')
        note "  pacman Required By: ${req:-none}"
        ;;
      python-numpy)
        note "python-numpy — OmaCursor Adwaita remaps"
        req=$(pacman -Qi python-numpy 2>/dev/null | awk -F': ' '/^Required By/{print $2}')
        note "  pacman Required By: ${req:-none}"
        ;;
      adw-gtk-theme)
        note "adw-gtk-theme — GTK theme Chroma paints over"
        ;;
      *)
        note "package: $pkg"
        ;;
    esac
    read -r -p "Drop $pkg? [y/N] " a || a=
    case $a in
      [yY]|[yY][eE][sS]) try_pkg_drop "$pkg" ;;
      *) note "kept $pkg" ;;
    esac
  done
}



# Tombstone + disable first so Service --quiet cannot resurrect wiring.
mkdir -p "$state"
touch "$state/uninstalled"
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin disable "$plugin_id" >/dev/null 2>&1 || true
fi

# Revert managed CSS / gsettings / a legacy Chroma-owned qt env first (no sudo).
if [[ -x $here/bin/chroma-apply ]]; then
  "$here/bin/chroma-apply" --revert || warn "revert reported an error"
fi

if hook_is_ours "$HOME/.config/omarchy/hooks/theme-set.d/chroma"; then
  rm -f "$HOME/.config/omarchy/hooks/theme-set.d/chroma"
elif [[ -f "$HOME/.config/omarchy/hooks/theme-set.d/chroma" ]]; then
  note "keeping $HOME/.config/omarchy/hooks/theme-set.d/chroma (not a Chroma hook)"
fi
# The XSETTINGS relay for root apps, if a Chroma before 1.3.37 left one.
xs_unit="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/chroma-xsettingsd.service"
if [[ -f $xs_unit ]] && grep -q 'chroma:managed' "$xs_unit"; then
  systemctl --user disable --now chroma-xsettingsd.service >/dev/null 2>&1 || true
  rm -f "$xs_unit" "${XDG_CONFIG_HOME:-$HOME/.config}/chroma/xsettingsd.conf"
  rmdir "${XDG_CONFIG_HOME:-$HOME/.config}/chroma" 2>/dev/null || true
  systemctl --user daemon-reload 2>/dev/null || true
fi

# gtk4-live-css that Chroma rebuilds: put stock gtk4 back, or a channel's next
# gtk4 would leave a stale one blocking updates.
gtk4_hook="$HOME/.config/omarchy/hooks/post-update.d/chroma-gtk4-live"
if [[ -f $gtk4_hook ]] && grep -q 'chroma-gtk4-live' "$gtk4_hook"; then
  if [[ -t 0 ]] && "$here/bin/chroma-gtk4-live" off; then
    :
  else
    rm -f "$gtk4_hook"
    warn "gtk4-live-css stays installed and won't be rebuilt; run: sudo pacman -S gtk4"
  fi
fi
# Only remove legacy Qt wiring with the exact "Managed by Chroma" marker.
# Bare "chroma" substring is not ownership (shared qt6ct.desktop especially).
remove_chroma_legacy() {
  local f="$1" mode="${2:-}"
  [[ -f $f ]] || return 0
  if grep -qF 'Managed by Chroma' "$f" 2>/dev/null; then
    rm -f "$f"
    return 0
  fi
  if [[ $mode == unique ]] && [[ ! -s $f ]]; then
    rm -f "$f"
    return 0
  fi
  note "keeping $f (no Managed by Chroma ownership marker)"
}
remove_chroma_legacy "$HOME/.config/hypr/chroma-envs.lua" unique
remove_chroma_legacy "$HOME/.config/environment.d/99-chroma-qt.conf" unique
remove_chroma_legacy "$HOME/.local/share/applications/qt6ct.desktop"

hl="$HOME/.config/hypr/hyprland.lua"
if [[ -f $hl ]] && grep -q 'hypr.chroma-envs' "$hl"; then
  tmp=$(mktemp)
  awk '
    /^-- Chroma: Qt platform theme override$/ { skip=1; next }
    skip && /^require\("hypr\.chroma-envs"\)$/ { skip=0; next }
    { skip=0; print }
  ' "$hl" >"$tmp" && mv -f "$tmp" "$hl"
  note "removed chroma require from hyprland.lua"
fi

need_root=0
root_done=0
[[ -f $state/root-linked || -f $state/root-synced ]] && need_root=1
[[ -f $state/root-teardown-pending ]] && need_root=1
[[ -f /etc/sudoers.d/chroma-sync-root ]] && need_root=1



# Remember root flag + package ledger before state wipe.
root_linked=0
[[ -f $state/root-linked || -f $state/root-synced || -f $state/root-teardown-pending ]] && root_linked=1
[[ -f /etc/systemd/system/chroma-root-sync.path ]] && root_linked=1
need_root=$root_linked
[[ -f /etc/sudoers.d/chroma-sync-root ]] && need_root=1
mapfile -t pkgs_we_pulled < <(grep -v '^[[:space:]]*$' "$state/pkgs-installed" 2>/dev/null || true)

rm -rf "$HOME/.local/share/chroma"
rm -rf "$HOME/.cache/omarchy/chroma"
find "$state" -mindepth 1 ! -name uninstalled -delete 2>/dev/null || true
touch "$state/uninstalled"
# Remember that root teardown is still needed. Prefer a user-writable flag —
# older link-root left root-owned root-linked which made `touch` abort under
# set -e and skipped teardown entirely.
if (( root_linked )); then
  if ! touch "$state/root-linked" 2>/dev/null; then
    # Root-owned marker: drop a side flag and clear the bad marker in teardown.
    touch "$state/root-teardown-pending" 2>/dev/null || true
    need_root=1
  fi
fi
note "cleared state/cache (tombstone left so quiet install cannot resurrect)"

# Each step is one root command inside /root or /etc. Only links that point
# into your home come out, and what root had before (*.chroma-prelink) goes
# back. A teardown that can't finish keeps the root-linked note, so the next
# uninstall from a terminal tries again.
unlink_root_one() {
  local dest=$1 cur
  cur=$(elevate readlink -- "$dest" 2>/dev/null) || return 0
  [[ $cur == "$HOME"/* ]] || return 0
  elevate rm -f -- "$dest" || return 1
  if elevate test -e "$dest.chroma-prelink"; then
    elevate mv -T -- "$dest.chroma-prelink" "$dest" || return 1
  fi
}

# Root's checked copies: only a folder the copy marked as its own goes, and
# root's own (kept as *.chroma-prelink) comes back.
remove_root_copy_one() {
  local dest=$1
  elevate test -e "$dest/.chroma-root-sync" || return 0
  elevate rm -rf -- "$dest" || return 1
  if elevate test -e "$dest.chroma-prelink"; then
    elevate mv -T -- "$dest.chroma-prelink" "$dest" || return 1
  fi
}

root_teardown() {
  (( need_root )) || return 0
  note "removing root chroma wiring (password once — sudo on TTY)"
  root_done=0
  if elevate true \
    && { ! elevate test -e /etc/systemd/system/chroma-root-sync.path \
         || elevate systemctl disable --now chroma-root-sync.path; } \
    && elevate rm -f -- /etc/systemd/system/chroma-root-sync.path /etc/systemd/system/chroma-root-sync.service \
    && elevate systemctl daemon-reload \
    && elevate rm -rf -- /usr/local/lib/chroma \
    && remove_root_copy_one /root/.config/gtk-3.0 \
    && remove_root_copy_one /root/.config/gtk-4.0 \
    && unlink_root_one /root/.config/gtk-3.0 \
    && unlink_root_one /root/.config/gtk-4.0 \
    && unlink_root_one /root/.config/qt6ct \
    && unlink_root_one /root/.config/qt5ct \
    && unlink_root_one /root/.local/share/themes \
    && { ! elevate test -d /root/.local/share/themes \
         || elevate find /root/.local/share/themes -mindepth 1 -maxdepth 1 -type d \
              -name '*-chroma-[ab]' -exec rm -rf -- {} +; } \
    && elevate rm -f -- /etc/sudoers.d/chroma-sync-root; then
    root_done=1
    note "root chroma wiring removed"
  else
    warn "root teardown not finished — run this again from a terminal: $here/uninstall.sh"
  fi
}

if (( assume_yes )); then
  note "full wipe (--yes): root teardown + package drops inline"
  root_teardown
  if ((${#pkgs_we_pulled[@]})); then
    note "dropping only packages this install recorded pulling"
    try_pkg_drop "${pkgs_we_pulled[@]}"
  else
    note "no package ledger — skipping pkg drop (nothing this install recorded pulling)"
  fi
else
  root_teardown
  if ((${#pkgs_we_pulled[@]})); then
    ask_pkg_drop "${pkgs_we_pulled[@]}"
  else
    note "no package ledger — skipping pkg drop (nothing this install recorded pulling)"
  fi
fi

# Keep the note while root still has links to you (teardown failed or
# couldn't ask), so the next uninstall from a terminal finishes it.
if (( ! need_root || root_done )); then
  rm -f "$state/root-linked" "$state/root-synced" "$state/root-teardown-pending" 2>/dev/null || true
else
  mkdir -p "$state" 2>/dev/null && touch "$state/root-linked" 2>/dev/null || true
fi
rm -f "$state/armed-theme-hook" 2>/dev/null || true

note "done — no chroma hook/CSS blocks left"
if (( assume_yes )); then
  note "full wipe (--yes): removing plugin $plugin_id"
  if command -v omarchy >/dev/null 2>&1; then
    # Leave the tree before Omarchy deletes it out from under us.
    cd "${HOME:-/}" || cd /
    omarchy plugin remove "$plugin_id" --yes \
      || note "plugin remove failed — try: omarchy plugin remove $plugin_id --yes"
  else
    note "omarchy CLI missing — delete by hand: $here"
  fi
else
  note "plugin files remain at $here until you omit/remove the plugin"
  note "  omarchy plugin remove $plugin_id"
fi

exit 0
