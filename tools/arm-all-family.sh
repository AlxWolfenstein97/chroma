#!/usr/bin/env bash
# True one-shot IN for whatever of the AlxWolfenstein97 extender family is
# already installed (you pick plugins yourself with `plugin add`):
#   1. collect missing deps once → omarchy pkg add
#   2. arm theme-set (--yes)
#   3. only with --with-root: chroma --with-root (root GUI apps themed; read
#      the risk in Chroma's README first)
#
# Privileged steps use sudo on a TTY (may ask a few passwords). GTK / Appearance /
# cursors still arm if a root/SDDM step is declined.
#
# `omarchy plugin add …` only clones + enables the shell service. That service
# runs install.sh --quiet (restore armed wiring; no package installs). Boom-in
# = add plugins, then this script once. Piece-meal: each install.sh interactively.
#
#   ~/.config/omarchy/plugins/io.github.alxwolfenstein97.chroma/tools/arm-all-family.sh
set -euo pipefail

with_root=0
for arg in "$@"; do
  case $arg in
    --with-root) with_root=1 ;;
    *) printf 'arm-all-family: unknown option %s\n' "$arg" >&2; exit 2 ;;
  esac
done

base="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins"
plugins=(chroma omacursor omaobs omahud omaboot omavt omaoffice omaweb omasteam omachat)

# plugin → packages that install.sh may pull
declare -A pkgs_for=(
  [chroma]="adw-gtk-theme"
  [omacursor]="python-pillow python-numpy"
  [omaobs]="python-pillow"
  [omahud]="python-pillow"
  [omaboot]="python-pillow"
  [omavt]="python-pillow"
  [omaoffice]="python-pillow"
  [omachat]="dart-sass"
)
# OmaSteam's Millennium comes from the AUR and OmaWeb's LESS compiler from npm:
# their own install.sh adds them.

installed=()
for p in "${plugins[@]}"; do
  inst="$base/io.github.alxwolfenstein97.$p/install.sh"
  [[ -x $inst ]] || continue
  installed+=("$p")
done

if ((${#installed[@]} == 0)); then
  printf 'arm-all-family: nothing installed — plugin add first, then re-run\n' >&2
  exit 1
fi

printf 'arm-all-family: installed → %s\n' "${installed[*]}"

# ---- one package pass -------------------------------------------------------
declare -A want=()
for p in "${installed[@]}"; do
  # shellcheck disable=SC2206
  for pkg in ${pkgs_for[$p]}; do
    want[$pkg]=1
  done
done

missing=()
for pkg in "${!want[@]}"; do
  pacman -Q "$pkg" &>/dev/null || missing+=("$pkg")
done

if ((${#missing[@]})); then
  printf 'arm-all-family: installing deps once: %s\n' "${missing[*]}"
  if command -v omarchy >/dev/null 2>&1; then
    omarchy pkg add "${missing[@]}" || {
      printf 'arm-all-family: pkg add failed — fix packages, then re-run\n' >&2
      exit 1
    }
  else
    printf 'arm-all-family: omarchy CLI missing — pacman -S %s\n' "${missing[*]}" >&2
    exit 1
  fi
  # Attribute packages we just pulled to each plugin's ledger so uninstall
  # --yes can drop them later (install.sh --yes would see them as already present).
  for p in "${installed[@]}"; do
    state="$HOME/.local/state/omarchy/$p"
    mkdir -p "$state"
    # shellcheck disable=SC2206
    for pkg in ${pkgs_for[$p]}; do
      printf '%s\n' "${missing[@]}" | grep -qxF "$pkg" || continue
      grep -qxF "$pkg" "$state/pkgs-installed" 2>/dev/null \
        || printf '%s\n' "$pkg" >>"$state/pkgs-installed"
    done
  done
else
  printf 'arm-all-family: deps already present\n'
fi

# ---- arm each plugin (extras for root / SDDM / DRM) -------------------------
fail=0
for p in "${installed[@]}"; do
  inst="$base/io.github.alxwolfenstein97.$p/install.sh"
  args=(--yes)
  case $p in
    chroma) (( with_root )) && args+=(--with-root) ;;
  esac
  printf 'arm-all-family: %s %s\n' "$p" "${args[*]}"
  if ! "$inst" "${args[@]}"; then
    printf 'arm-all-family: %s failed\n' "$p" >&2
    fail=1
  fi
done

printf 'arm-all-family: done\n'
exit "$fail"
