# shellcheck shell=bash
# Takes out what Chroma up to 1.3.38 set up for apps run as root (--with-root).
# Chroma doesn't theme those any more. Sourced by install.sh and uninstall.sh,
# which bring elevate, note, $state; nothing here sets anything up.
#
# Each step is one root command inside /root or /etc. Only folders the root
# copy marked as its own and links into your home come out, and what root had
# before (*.chroma-prelink) goes back.

root_unit=${root_unit:-/etc/systemd/system/chroma-root-sync.path}

# Anything of yours left? The unit counts only if it watches your home.
root_left() {
  [[ -f $state/root-linked || -f $state/root-synced || -f $state/root-teardown-pending ]] && return 0
  [[ -f $root_unit ]] && grep -qF "=$HOME/" "$root_unit" 2>/dev/null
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
  cur=$(elevate readlink -- "$dest" 2>/dev/null) || return 0
  [[ $cur == "$HOME"/* ]] || return 0
  elevate rm -f -- "$dest" && root_put_back "$dest"
}

# Copies from 1.3.36 to 1.3.38.
remove_root_copy_one() {
  local dest=$1
  elevate test -e "$dest/.chroma-root-sync" || return 0
  elevate rm -rf -- "$dest" && root_put_back "$dest"
}

root_remove() {
  elevate true \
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
    && elevate rm -f -- /etc/sudoers.d/chroma-sync-root \
    && rm -f "$state/root-linked" "$state/root-synced" "$state/root-teardown-pending"
}
