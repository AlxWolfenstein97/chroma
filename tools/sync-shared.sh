#!/usr/bin/env bash
# Keep the family's shared code identical in every plugin that ships a copy.
#   omakit.py  source: this folder        -> lib/omakit.py in the picker plugins
#   roles.py   source: OmaWeb's color recipe -> lib/roles.py in OmaSteam, OmaChat
#   app_watch.py  source: this folder     -> tests/app_watch.py where there's a tests/app-watch.txt
#   oma-update-notice  source: Chroma's bin/ -> bin/oma-update-notice in every family plugin
# Run it from your clones (all side by side, e.g. ~/Work/<repo>), or point
# OMA_WORK at the folder that holds them. --check only reports copies that
# differ (exit 1) and changes nothing. Commit and push each changed plugin.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="${OMA_WORK:-$(dirname "$(dirname "$here")")}"
check=0
[[ ${1:-} == --check ]] && check=1
status=0

sync_one() { # <source> <plugin> <path in plugin>
  local src=$1 plugin=$2 dest="$work/$2/$3"
  if [[ ! -d $work/$plugin ]]; then
    echo "missing  $plugin (no clone in $work)"; status=1
  elif cmp -s "$src" "$dest"; then
    echo "same     $plugin/$3"
  elif (( check )); then
    echo "differs  $plugin/$3"; status=1
  else
    cp "$src" "$dest"; echo "synced   $plugin/$3"
  fi
}

for plugin in chroma omaboot omachat omacursor omahud omaobs omaoffice omasteam omavt omaweb; do
  [[ $plugin == chroma ]] || sync_one "$here/../bin/oma-update-notice" "$plugin" bin/oma-update-notice
done
for plugin in omacursor omavt omaboot omaobs omahud omaoffice; do
  sync_one "$here/omakit.py" "$plugin" lib/omakit.py
done
for plugin in chroma omaboot omahud omamenu omaobs omaoffice omarchy-lock-sound omarchy-hev-suit-sound-hooks; do
  sync_one "$here/app_watch.py" "$plugin" tests/app_watch.py
done
roles="$work/omaweb/lib/omaweb/roles.py"
for plugin in omasteam omachat; do
  sync_one "$roles" "$plugin" lib/roles.py
done
exit $status
