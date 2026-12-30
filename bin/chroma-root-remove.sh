# shellcheck shell=bash
# Takes out what Chroma up to 1.3.38 set up for apps run as root (--with-root).
# Chroma doesn't theme those any more. Sourced by install.sh and uninstall.sh,
# which bring elevate, note, $state; nothing here sets anything up.
#
# Each step is one root command inside /root or /etc. The units, the checker
# and root's copies are shared by the whole computer, so they only come out
# when the units say they were set up for you; a note in your home isn't
# enough. Links come out only if they point into your home. What root had
# before (*.chroma-prelink) goes back.

root_unit=${root_unit:-/etc/systemd/system/chroma-root-sync.path}
root_service=${root_service:-/etc/systemd/system/chroma-root-sync.service}

# Whose is the system-wide part? Prints mine, other, unclear (the units
# disagree, or say nothing) or none (no units). The path unit lists the home it
# watches, the service the account it copies from. Both are world-readable.
root_owner() {
  local line me path_says="" service_says=""
  me=$(id -un) || return 1
  # A unit without Chroma's own mark isn't one Chroma may judge or remove.
  for line in "$root_unit" "$root_service"; do
    if [[ -e $line || -L $line ]] && ! grep -qxF '# chroma:managed' -- "$line" 2>/dev/null; then
      echo unclear; return 0
    fi
  done
  if [[ -e $root_unit || -L $root_unit ]]; then
    path_says=unclear
    while IFS= read -r line; do
      [[ $line == PathChanged=* ]] || continue
      if [[ $line == "PathChanged=$HOME/"* ]]; then line=mine; else line=other; fi
      if [[ $path_says == unclear ]]; then path_says=$line
      elif [[ $path_says != "$line" ]]; then path_says=unclear; break; fi
    done < <(cat -- "$root_unit" 2>/dev/null)
  fi
  if [[ -e $root_service || -L $root_service ]]; then
    service_says=unclear
    while IFS= read -r line; do
      case $line in
        "ExecStart=/usr/local/lib/chroma/chroma-root-sync $me") service_says=mine ;;
        "ExecStart=/usr/local/lib/chroma/chroma-root-sync "?*) service_says=other ;;
      esac
    done < <(cat -- "$root_service" 2>/dev/null)
  fi
  case $path_says:$service_says in
    :) echo none ;;
    mine:mine|mine:|:mine) echo mine ;;
    other:other|other:|:other) echo other ;;
    *) echo unclear ;;
  esac
}

# Anything of yours left? The unit counts only if it watches your home.
root_left() {
  [[ -f $state/root-linked || -f $state/root-synced || -f $state/root-teardown-pending ]] && return 0
  [[ -f $root_unit ]] && grep -qF "=$HOME/" "$root_unit" 2>/dev/null
}

# Real folders all the way down to $1: no links, root's, writable by nobody
# else. Root deletes nothing below anything else.
root_trusted() {
  local d=$1
  while [[ $d == /*/* || $d == /root || $d == /usr ]]; do
    [[ -n $(elevate find "$d" -maxdepth 0 -type d -user root ! -perm /022 -print 2>/dev/null) ]] || return 1
    d=${d%/*}
  done
}

root_put_back() {
  local dest=$1
  if elevate test -e "$dest.chroma-prelink"; then
    elevate mv -T -- "$dest.chroma-prelink" "$dest" || return 1
  fi
}

# Links from before 1.3.36.
unlink_root_one() {
  local dest=$1 cur
  root_trusted "${dest%/*}" || return 0
  cur=$(elevate readlink -- "$dest" 2>/dev/null) || return 0
  [[ $cur == "$HOME"/* ]] || return 0
  elevate rm -f -- "$dest" && root_put_back "$dest"
}

# Copies from 1.3.36 to 1.3.38: only the files the checker wrote. If root apps
# saved something of their own next to them, the folder stays.
remove_root_copy_one() {
  local dest=$1
  elevate test -e "$dest/.chroma-root-sync" || return 0
  if ! root_trusted "$dest"; then
    note "left $dest alone: it's a link, or not only root's"
    return 0
  fi
  elevate rm -f -- "$dest/settings.ini" "$dest/gtk.css" || return 1
  if [[ -n $(elevate find "$dest" -mindepth 1 -maxdepth 1 ! -name .chroma-root-sync -print -quit) ]]; then
    note "kept $dest: it holds files that aren't Chroma's (root's older ones, if any, are in $dest.chroma-prelink)"
    elevate rm -f -- "$dest/.chroma-root-sync"
    return
  fi
  elevate rm -f -- "$dest/.chroma-root-sync" && elevate rmdir -- "$dest" && root_put_back "$dest"
}

# Root's Chroma themes, each marked as a copy.
remove_root_themes() {
  local found mark
  local -a marks
  root_trusted /root/.local/share/themes || return 0
  found=$(elevate find /root/.local/share/themes -mindepth 2 -maxdepth 2 -type f \
    -path '*-chroma-[ab]/.chroma-root-sync') || return 1
  # Not a while-read loop: elevate needs the terminal as stdin.
  mapfile -t marks <<<"$found"
  for mark in "${marks[@]}"; do
    mark=${mark%$'\r'}
    [[ $mark == /root/.local/share/themes/*-chroma-[ab]/.chroma-root-sync ]] || continue
    root_trusted "${mark%/*}" || continue
    elevate rm -rf -- "${mark%/.chroma-root-sync}" || return 1
  done
}

remove_root_checker() {
  local dir=/usr/local/lib/chroma
  root_trusted "$dir" || return 0
  elevate rm -f -- "$dir/chroma-root-sync" && elevate rmdir --ignore-fail-on-non-empty -- "$dir"
}

# Links from before 1.3.36 only ever come out as links, and before any copy is
# looked at: an interrupted upgrade can leave both.
unlink_root_links() {
  unlink_root_one /root/.config/gtk-3.0 \
    && unlink_root_one /root/.config/gtk-4.0 \
    && unlink_root_one /root/.config/qt6ct \
    && unlink_root_one /root/.config/qt5ct \
    && unlink_root_one /root/.local/share/themes
}

# The system-wide part, once it's known to be yours. The units go last: they
# say whose it is, so a removal that stops halfway can still be finished.
remove_root_shared() {
  { ! elevate test -e "$root_unit" || elevate systemctl disable --now chroma-root-sync.path; } \
    && unlink_root_links \
    && remove_root_copy_one /root/.config/gtk-3.0 \
    && remove_root_copy_one /root/.config/gtk-4.0 \
    && remove_root_themes \
    && remove_root_checker \
    && elevate rm -f -- "$root_unit" "$root_service" \
    && elevate systemctl daemon-reload
}

# No units, so nothing says whose these are. Nothing runs them or refreshes
# them any more: they stay, and you're told.
root_name_unowned() {
  local f
  for f in /usr/local/lib/chroma /root/.config/gtk-3.0/.chroma-root-sync /root/.config/gtk-4.0/.chroma-root-sync; do
    if elevate test -e "$f"; then
      note "left ${f%/.chroma-root-sync} alone: an old Chroma made it, but nothing says for which account"
    fi
  done
  return 0
}

root_remove() {
  local owner
  owner=$(root_owner) || return 1
  if [[ $owner == unclear ]]; then
    warn "can't tell which account $root_unit and $root_service belong to, so nothing was removed; look at them first"
    return 1
  fi
  elevate true || return 1
  case $owner in
    mine) remove_root_shared || return 1 ;;
    other) note "the root theming on this computer was set up for another account; that part stays" ;;
    none) root_name_unowned ;;
  esac
  unlink_root_links \
    && rm -f "$state/root-linked" "$state/root-synced" "$state/root-teardown-pending"
}
