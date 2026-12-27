#!/bin/bash
#
# Chroma installer. Safe to re-run: rewrites what it owns, leaves the rest alone.
#
# Flags:
#   --yes         answer yes to everything (what arm-all-family passes)
#   --quiet       the shell service: restore what's armed; no package installs
#   --with-root   root apps follow too, from root-owned checked copies (sudo,
#                 from a terminal). Implied when an older Chroma linked root's
#                 GTK folders to yours: those links have to go.
#
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Update notice: asked in a terminal; --yes counts as yes; the quiet start-up
# only restores an earlier yes.
case " $* " in
  *" --quiet "*) "$here/bin/oma-update-notice" --restore io.github.alxwolfenstein97.chroma >/dev/null 2>&1 || true ;;
  *" --yes "*|*" -y "*) "$here/bin/oma-update-notice" --arm io.github.alxwolfenstein97.chroma || true ;;
  *) "$here/bin/oma-update-notice" --offer io.github.alxwolfenstein97.chroma || true ;;
esac
plugin_id="io.github.alxwolfenstein97.chroma"
quiet=0
assume_yes=0
with_root=0
no_pkgs=0
for arg in "$@"; do
  case $arg in
    --yes|-y) assume_yes=1 ;;
    --quiet) quiet=1; no_pkgs=1 ;;  # Service: no package installs; arm-all / interactive own deps
    --with-root) with_root=1 ;;
  esac
done

note() { (( quiet )) || printf 'chroma: %s\n' "$1"; }
warn() { printf 'chroma: %s\n' "$1" >&2; }

# Root, one system command at a time, and only from a terminal where sudo can
# ask: sudo finds each command on its own secure_path. Never a script, never
# pkexec (it would ask through a dialog with nobody at the terminal).
elevate() {
  [[ -t 0 ]] || return 126
  command -v sudo >/dev/null 2>&1 || return 127
  command sudo -- "$@"
}

# If a previous --with-root-before-apply left ~/.config/gtk-* owned by root,
# reclaim them so chroma-apply can write CSS.
repair_root_owned_gtk() {
  local -a owned=()
  local p
  for p in "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0"; do
    [[ -e $p ]] || continue
    [[ -O $p ]] && continue
    owned+=("$p")
  done
  ((${#owned[@]})) || return 0
  warn "reclaiming root-owned GTK config dirs from a bad prior root-link: ${owned[*]}"
  elevate chown -R "$USER:" "${owned[@]}" \
    || warn "could not chown ${owned[*]} — apply may fail until fixed"
}

hooks="$HOME/.config/omarchy/hooks/theme-set.d"
hypr="$HOME/.config/hypr"
state="$HOME/.local/state/omarchy/chroma"
runtime_dir="${XDG_RUNTIME_DIR:-/tmp}/omarchy-chroma"
pkgs_stamp="$runtime_dir/pkgs-prompted"

# Tombstone from uninstall. Disable-first in uninstall.sh means a later quiet
# Service run is a re-enable / re-add — clear tombstone + prompt stamps so the
# Theme-set hook and package prompts can run again after wipe.
if [[ -f $state/uninstalled ]]; then
  # Per-plugin prompt stamps + shared Pillow claim. Claim survives an ignored
  # claim and would block pillow-only plugins (OmaBoot/OmaVT/OmaOBS) on
  # same-session reinstall — drop it with the tombstone. Shell restart does
  # *not* clear these (XDG_RUNTIME_DIR); only logout/reboot or reinstall.
  rm -f "$state/uninstalled" "$pkgs_stamp"     "$runtime_dir/drm-prompted"     "$state/udev-prompted" "$state/udev-skipped" 2>/dev/null || true
  style_rt="${XDG_RUNTIME_DIR:-/tmp}/omarchy-style-extenders"
  mkdir -p "$style_rt"
  (
    flock 8
    ledger="$style_rt/shared-pkgs-claimed"
    if [[ -f $ledger ]]; then
      grep -vxF python-pillow "$ledger" >"$ledger.tmp" 2>/dev/null || true
      if [[ -s $ledger.tmp ]]; then
        mv -f "$ledger.tmp" "$ledger"
      else
        rm -f "$ledger" "$ledger.tmp"
      fi
    fi
  ) 8>"$style_rt/pkgs.lock"
fi


mkdir -p "$hooks" "$state"

# Before 1.3.36, --with-root linked root's GTK folders to yours, where GTK also
# reads which modules to load. Any run from a terminal replaces the links with
# the checked copies; the quiet start-up can't ask sudo, so it asks you to.
(( ! quiet )) && [[ -f $state/root-linked ]] && with_root=1

root_links_remind() {
  local stamp="$runtime_dir/root-links-reminded"
  [[ ! -e $stamp ]] && command -v omarchy-notification-send >/dev/null 2>&1 || return 0
  if omarchy-notification-send --app-name Chroma -u critical --sticky -g "󰒃" \
    "Chroma needs your password once" \
    "An older version linked root's GTK folders to yours, so files in your home can run code in root apps. This replaces the links with checked copies." \
    --action "Fix it" omarchy-launch-floating-terminal-with-presentation \
    --with "$here/install.sh" --with-root >/dev/null 2>&1; then
    mkdir -p "$runtime_dir" && : >"$stamp"
  fi
  return 0
}

# Chroma 1.3.24 to 1.3.36 ran an XSETTINGS relay as you so open root apps
# repainted on a switch. GTK takes module names from XSETTINGS too, so root
# apps shouldn't be handed one from your account: take it out, on any run.
remove_xsettings_relay() {
  local conf_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  local unit="$conf_home/systemd/user/chroma-xsettingsd.service"
  [[ -f $unit ]] && grep -q 'chroma:managed' "$unit" || return 0
  systemctl --user disable --now chroma-xsettingsd.service >/dev/null 2>&1 || true
  rm -f "$unit" "$conf_home/chroma/xsettingsd.conf"
  rmdir "$conf_home/chroma" 2>/dev/null || true
  systemctl --user daemon-reload >/dev/null 2>&1 || true
  note "removed the XSETTINGS relay; root apps pick up a new theme when you open them"
}
remove_xsettings_relay

# --- marketplace consent: theme-set hook is opt-in -----------
# Quiet Service must not write user config unless previously armed.
# Interactive asks; --yes arms it. An existing Chroma hook counts as armed.
arm_theme_hook=0
# A theme-set hook is ours only when it carries our marker (or the signature of
# a pre-marker release). Same-named files from other projects are left alone.
hook_is_ours() {
  local f="$1"
  [[ -f $f ]] || return 1
  grep -qF 'chroma:managed-hook' "$f" 2>/dev/null && return 0
  grep -qE 'CHROMA_PLUGIN_DIR|chroma-apply' "$f" 2>/dev/null
}

hook_is_ours "$hooks/chroma" && arm_theme_hook=1
(( assume_yes )) && arm_theme_hook=1
[[ -f $state/armed-theme-hook ]] && arm_theme_hook=1
if (( ! quiet && ! assume_yes )); then
  if (( ! arm_theme_hook )); then
    printf '%s' "chroma: install theme-set auto-sync hook? [Y/n] "
    read -r _ans || _ans=
    case ${_ans:-Y} in [nN]|[nN][oO]) arm_theme_hook=0 ;; *) arm_theme_hook=1 ;; esac
  fi
fi
if (( arm_theme_hook )); then touch "$state/armed-theme-hook"; else rm -f "$state/armed-theme-hook"; fi

chmod 755 "$here/bin/chroma-apply" "$here/bin/chroma-gtk4-live" \
  "$here/bin/chroma-boot-install" \
  "$here/bin/chroma-bounded-run" "$here/omarchy/theme-set-hook" \
  2>/dev/null || true

# ------------------------------------------------------------------ packages
# adw-gtk-theme: GTK3 apps only honour libadwaita-style @define-color variables
# when the active gtk-theme is adw-gtk3 / adw-gtk3-dark. Without it, Chroma still
# writes CSS, but classic GTK3 chrome often stays beige (Accord-like). Not Pillow —
# Chroma has no Appearance carousel to warm (silent theme-set sync instead).
# Deliberately NOT qt6ct: Omarchy 4.6 ships qtengine and sets
# QT_QPA_PLATFORMTHEME=qtengine itself. Chroma is GTK-only; forcing qt6ct or the
# old gtk3 platform theme would fight the shell's Qt theming.
#
# Packages need sudo. Shared python-pillow claimed under a flock so parallel
# install.sh runs do not each race a Pillow pull. Scan pacman -Q first.
pull_pkgs() {
  local -a missing=()
  local pkg
  local style_rt="${XDG_RUNTIME_DIR:-/tmp}/omarchy-style-extenders"
  local shared_ledger="$style_rt/shared-pkgs-claimed"
  local claim_tmp
  mkdir -p "$style_rt" "$runtime_dir" "$state"

  for pkg in "$@"; do
    pacman -Q "$pkg" &>/dev/null || missing+=("$pkg")
  done

  if ((${#missing[@]})); then
    claim_tmp=$(mktemp)
    (
      flock 8
      local claimed="" line
      [[ -f $shared_ledger ]] && claimed=$(cat "$shared_ledger" 2>/dev/null || true)
      local -a still=()
      for pkg in "${missing[@]}"; do
        if [[ $pkg == python-pillow ]] && grep -qxF python-pillow <<<"$claimed"; then
          continue
        fi
        still+=("$pkg")
        if [[ $pkg == python-pillow ]]; then
          printf '%s\n' python-pillow >>"$shared_ledger"
        fi
      done
      printf '%s\n' "${still[@]}" >"$claim_tmp"
    ) 8>"$style_rt/pkgs.lock"
    mapfile -t missing <"$claim_tmp"
    rm -f "$claim_tmp"
    # drop empty line from mapfile
    local -a cleaned=()
    for pkg in "${missing[@]}"; do
      [[ -n $pkg ]] && cleaned+=("$pkg")
    done
    missing=("${cleaned[@]}")
  fi

  if ((${#missing[@]} == 0)); then
    rm -f "$pkgs_stamp"
    return 0
  fi

  if ! command -v omarchy >/dev/null 2>&1; then
    warn "Chroma needs ${missing[*]} for: GTK / libadwaita theme sync with Omarchy palettes — install manually: pacman -S ${missing[*]}"
    return 1
  fi

  note "Chroma needs ${missing[*]} — GTK / libadwaita theme sync with Omarchy palettes"
  # Inline pkg add (interactive or --yes). Prompts stay in this TTY.
  printf '%s\n' "Chroma"
  printf '%s\n' "io.github.alxwolfenstein97.chroma"
  printf '%s\n' "GTK / libadwaita theme sync with Omarchy palettes"
  printf '%s\n' "────────────────────────────────"
  printf '%s\n' "Needs to install (sudo / pacman) — only packages missing on this system:"
  for pkg in "${missing[@]}"; do
    case $pkg in
      adw-gtk-theme) printf '  • %s — %s\n' "$pkg" 'GTK theme Chroma paints over' ;;
      *) printf '  • %s\n' "$pkg" ;;
    esac
  done
  printf '%s\n' "────────────────────────────────"
  printf '%s\n' ""
  if omarchy pkg add "${missing[@]}"; then
    mkdir -p "$state"
    local pkg
    for pkg in "${missing[@]}"; do
      grep -qxF "$pkg" "$state/pkgs-installed" 2>/dev/null \
        || printf '%s\n' "$pkg" >>"$state/pkgs-installed"
    done
    rm -f "$pkgs_stamp"
    # Flip gtk-theme to adw-gtk3* as soon as the package lands (arm-all may
    # have installed it already — then the later apply path covers it).
    if [[ -n ${PULL_PKGS_AFTER:-} ]]; then
      # shellcheck disable=SC2086
      eval "$PULL_PKGS_AFTER" || true
    fi
    return 0
  fi
  warn "Chroma could not install: ${missing[*]}"
  return 1
}

if (( ! no_pkgs )); then
  # After adw-gtk lands, re-apply so gtk-theme flips to adw-gtk3*.
  PULL_PKGS_AFTER="\"$here/bin/chroma-apply\" --no-restart --no-root" \
    pull_pkgs adw-gtk-theme || true
fi

# --------------------------------------------------------------- theme hook
if (( arm_theme_hook )); then
  if [[ -f $hooks/chroma ]] && ! hook_is_ours "$hooks/chroma"; then
    backup="$hooks/chroma.pre-chroma.$(date +%Y%m%d%H%M%S)"
    cp -p "$hooks/chroma" "$backup"
    note "backed up foreign hook → $backup"
  fi
  install -m 755 "$here/omarchy/theme-set-hook" "$hooks/chroma"
  note "hook: $hooks/chroma"
else
  # Disarmed: drop our old hook, but never delete a file someone else wrote.
  if hook_is_ours "$hooks/chroma"; then rm -f "$hooks/chroma"; fi
  note "theme-set hook skipped — run install.sh again to add it"
fi

# ---------------------------------------------- undo any prior qt6ct wiring
# Only remove files that carry the exact ownership marker "Managed by Chroma".
# A bare "chroma" substring is not enough — a user-edited qt6ct.desktop (or
# other shared path) may mention Chroma without being ours.
remove_chroma_legacy() {
  local f="$1" mode="${2:-}"
  [[ -f $f ]] || return 0
  if grep -qF 'Managed by Chroma' "$f" 2>/dev/null; then
    rm -f "$f"
    return 0
  fi
  # Empty stub left under a Chroma-unique name — safe to drop.
  if [[ $mode == unique ]] && [[ ! -s $f ]]; then
    rm -f "$f"
    return 0
  fi
  note "keeping $f (no Managed by Chroma ownership marker)"
}
remove_chroma_legacy "$hypr/chroma-envs.lua" unique
remove_chroma_legacy "$HOME/.config/environment.d/99-chroma-qt.conf" unique
remove_chroma_legacy "$HOME/.local/share/applications/qt6ct.desktop"
hl="$hypr/hyprland.lua"
if [[ -f $hl ]] && grep -q 'hypr.chroma-envs' "$hl"; then
  tmp=$(mktemp)
  awk '
    /^-- Chroma: Qt platform theme override$/ { skip=1; next }
    skip && /^require\("hypr\.chroma-envs"\)$/ { skip=0; next }
    { skip=0; print }
  ' "$hl" >"$tmp" && mv -f "$tmp" "$hl"
  note "removed leftover qt6ct hypr override"
fi

# Reclaim ~/.config/gtk-* if a prior root-link left them owned by root.
repair_root_owned_gtk

run_apply() {
  local extra=()
  (( $# )) && extra=("$@")
  # Prefer python3 so a lost +x bit cannot silently skip theming.
  if command -v python3 >/dev/null 2>&1; then
    python3 "$here/bin/chroma-apply" "${extra[@]}"
  elif [[ -x $here/bin/chroma-apply ]]; then
    "$here/bin/chroma-apply" "${extra[@]}"
  else
    return 127
  fi
}

# ------------------------------------------------------------------- apply
# MUST run before --with-root so ~/.config/gtk-* exist as the user. Linking
# first on a fresh machine mkdir'd those dirs as root and blocked all CSS.
if (( arm_theme_hook )); then
  if (( quiet )); then
    run_apply --no-restart --no-root >/dev/null 2>&1 || true
  else
    if run_apply --no-restart; then
      note "GTK palette applied"
    else
      warn "initial apply failed — check ~/.local/state/omarchy/current/theme/colors.toml"
    fi
    # Verify adw-gtk is actually selected when the package is present.
    if pacman -Q adw-gtk-theme &>/dev/null && command -v gsettings >/dev/null 2>&1; then
      _gtk=$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null || true)
      case $_gtk in
        *adw-gtk3*) ;;
        *)
          warn "gtk-theme is ${_gtk:-unknown} after apply (want adw-gtk3*) — retrying"
          run_apply --no-restart || true
          ;;
      esac
    fi
  fi
elif (( ! arm_theme_hook )); then
  note "GTK apply skipped until theme-set hook is armed"
fi

# ---------------------------------------------------------------- root copy
# Apps run as root (BleachBit through pkexec or sudo) follow your theme from
# root-owned copies, never from your files: a small checker, installed
# root-owned in /usr/local/lib/chroma, is started by a system path unit when
# your GTK settings change. It copies only a short list of settings (never
# gtk-modules) and color rules, on top of the system's own base theme. What
# root had in its gtk folders is kept as *.chroma-prelink and put back by the
# uninstaller. Every root step is one command, from a terminal only.
root_lib=/usr/local/lib/chroma
root_units=(chroma-root-sync.path chroma-root-sync.service)

# Older Chroma linked root's folders to yours: take those links out.
unlink_old_root_one() {
  local dest=$1 cur
  cur=$(elevate readlink -- "$dest" 2>/dev/null) || return 0
  [[ $cur == "$HOME"/* ]] || return 0
  elevate rm -f -- "$dest" || return 1
  if elevate test -e "$dest.chroma-prelink"; then
    elevate mv -T -- "$dest.chroma-prelink" "$dest" || return 1
  fi
}

# Root's own gtk folder, if it has one, is kept aside for the uninstaller.
keep_root_own() {
  local dest=$1 backup
  elevate test -e "$dest/.chroma-root-sync" && return 0
  elevate test -e "$dest" || return 0
  backup="$dest.chroma-prelink"
  elevate test -e "$backup" && backup+=".$(date +%Y%m%d%H%M%S)"
  elevate mv -T -- "$dest" "$backup" || return 1
  note "kept root's own $dest as $backup"
}

sync_root() {
  local tmpd user
  user=$(id -un)
  tmpd=$(mktemp -d) || return 1
  cat >"$tmpd/chroma-root-sync.service" <<UNIT
# chroma:managed
[Unit]
Description=Chroma: root GTK apps follow $user's theme (checked copies)

[Service]
Type=oneshot
ExecStartPre=/usr/bin/sleep 1
ExecStart=$root_lib/chroma-root-sync $user
NoNewPrivileges=yes
PrivateNetwork=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=read-only
ReadWritePaths=/root/.config /root/.local/share
CapabilityBoundingSet=CAP_DAC_READ_SEARCH
RestrictAddressFamilies=AF_UNIX
ProtectKernelTunables=yes
ProtectControlGroups=yes
UNIT
  cat >"$tmpd/chroma-root-sync.path" <<UNIT
# chroma:managed
[Unit]
Description=Chroma: watch $user's GTK settings for root apps

[Path]
PathChanged=$HOME/.config/gtk-3.0/settings.ini
PathChanged=$HOME/.config/gtk-4.0/settings.ini
PathChanged=$HOME/.config/gtk-4.0/gtk.css

[Install]
WantedBy=multi-user.target
UNIT
  elevate install -D -m 0755 -o root -g root -- "$here/bin/chroma-root-sync" "$root_lib/chroma-root-sync" \
    && elevate install -m 0644 -o root -g root -- "$tmpd/chroma-root-sync.service" "$tmpd/chroma-root-sync.path" /etc/systemd/system/ \
    && unlink_old_root_one /root/.config/gtk-3.0 \
    && unlink_old_root_one /root/.config/gtk-4.0 \
    && unlink_old_root_one /root/.local/share/themes \
    && keep_root_own /root/.config/gtk-3.0 \
    && keep_root_own /root/.config/gtk-4.0 \
    && elevate mkdir -p -- /root/.config /root/.local/share/themes \
    && elevate systemctl daemon-reload \
    && elevate systemctl enable --now chroma-root-sync.path \
    && elevate systemctl start chroma-root-sync.service
  local rc=$?
  rm -rf "$tmpd"
  (( rc == 0 )) || return 1
  rm -f "$state/root-linked"
  printf 'root-owned copies from %s, refreshed by chroma-root-sync.path\n' "$root_lib/chroma-root-sync" \
    >"$state/root-synced"
}

# Optional — after apply so user GTK dirs already exist. Failure must not
# abort GTK arming (arm-all continues either way).
if (( with_root )); then
  if [[ -f $state/root-synced && -f $root_lib/chroma-root-sync ]] \
    && [[ "$(<"$here/bin/chroma-root-sync")" == "$(<"$root_lib/chroma-root-sync")" ]]; then
    note "root copies already set up ($state/root-synced)"
  else
    note "setting up root's checked copies (password once — sudo on TTY)"
    if sync_root; then
      note "root apps follow your theme from root-owned copies"
    else
      warn "root setup failed — GTK theming still armed; re-run: $here/install.sh --with-root"
    fi
  fi
else
  if [[ -f $state/root-linked ]]; then
    warn "root's GTK folders still link to yours (older Chroma); run once from a terminal: $here/install.sh --with-root"
    root_links_remind
  elif [[ ! -f $state/root-synced ]]; then
    note "root apps: run '$here/install.sh --with-root' once to theme sudo/pkexec BleachBit"
  fi
fi

# Match siblings — keep the Service enabled after uninstall→re-arm / arm-all.
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin enable "$plugin_id" >/dev/null 2>&1 || true
fi

note "done — Qt stays on Omarchy's qtengine platform theme; GTK is fully chroma's"
exit 0
