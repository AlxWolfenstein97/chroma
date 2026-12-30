#!/bin/bash
# Lightweight self-check for Chroma (no full Accord-style suite).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fail=0
pass() { printf 'ok  %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; fail=1; }

[[ -x $here/bin/chroma-apply ]] || bad "chroma-apply not executable"
[[ -x $here/bin/chroma-boot-install ]] || bad "chroma-boot-install not executable"
[[ -x $here/bin/chroma-bounded-run ]] || bad "chroma-bounded-run not executable"
[[ -f $here/manifest.json ]] || bad "manifest.json missing"

# Hermetic apply against a temp theme.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/theme" "$tmp/gtk4" "$tmp/gtk3" "$tmp/state" "$tmp/themes"
cat >"$tmp/theme/colors.toml" <<'EOF'
mode = "dark"
accent = "#FF3D9A"
background = "#0B0618"
foreground = "#F2E8FF"
dark_background = "#070412"
darker_background = "#04020C"
lighter_background = "#1A1030"
muted = "#5A4A78"
selection = "#2A1848"
red = "#FF3355"
green = "#3DFF9A"
yellow = "#FFD400"
blue = "#5B7CFF"
magenta = "#FF3D9A"
cyan = "#00E8FF"
EOF

export CHROMA_THEME_DIR="$tmp/theme"
export CHROMA_GTK4_CSS="$tmp/gtk4/gtk.css"
export CHROMA_GTK3_CSS="$tmp/gtk3/gtk.css"
export CHROMA_GTK4_INI="$tmp/gtk4/settings.ini"
export CHROMA_GTK3_INI="$tmp/gtk3/settings.ini"
export CHROMA_PACMAN_DB="$tmp/pacman-local"
mkdir -p "$CHROMA_PACMAN_DB"
export CHROMA_STATE_DIR="$tmp/state"
export CHROMA_THEMES_DIR="$tmp/themes"
export CHROMA_NO_GSETTINGS=1
export CHROMA_QT_ENV_FILE="$tmp/environment.d/99-chroma-qt.conf"

# settings.ini is shared with the user and other Omarchy tooling. Seed
# unrelated keys plus the pre-Chroma values of the keys Chroma owns so the
# merge/rollback path is exercised instead of a file-replacement path.
for d in gtk4 gtk3; do
  cat >"$tmp/$d/settings.ini" <<'EOF'
[Settings]
gtk-enable-animations=false
gtk-decoration-layout=menu:close
gtk-theme-name=Adwaita
gtk-font-name=Original 10
EOF
done

# A user-written environment.d override must survive apply/revert. Only files
# carrying Chroma's ownership marker (or an empty Chroma-unique stub) are ours.
mkdir -p "$tmp/environment.d"
printf 'QT_QPA_PLATFORMTHEME=qt6ct\n' >"$CHROMA_QT_ENV_FILE"

if out=$("$here/bin/chroma-apply" --no-restart --no-root); then
  pass "apply dark fixture"
else
  bad "apply dark fixture"
fi

# Apply merges Chroma's keys into settings.ini instead of replacing the file.
for d in gtk4 gtk3; do
  ini="$tmp/$d/settings.ini"
  grep -q '^gtk-enable-animations=false$' "$ini" \
    && pass "$d settings.ini keeps gtk-enable-animations" \
    || bad "$d settings.ini lost gtk-enable-animations"
  grep -q '^gtk-decoration-layout=menu:close$' "$ini" \
    && pass "$d settings.ini keeps gtk-decoration-layout" \
    || bad "$d settings.ini lost gtk-decoration-layout"
  grep -q '^# chroma:managed$' "$ini" \
    && pass "$d settings.ini carries marker" \
    || bad "$d settings.ini missing marker"
done

grep -q 'accent_bg_color #ff3d9a' "$tmp/gtk4/gtk.css" && pass "gtk4 accent" || bad "gtk4 accent"

# Apply must not delete a user-owned environment.d file (ownership marker).
[[ -f $CHROMA_QT_ENV_FILE ]] && grep -q 'qt6ct' "$CHROMA_QT_ENV_FILE" \
  && pass "apply keeps unowned environment.d file" \
  || bad "apply deleted an unowned environment.d file"

# GTK3 uses a generated wrapper theme so it can repaint live.
wrap=$(sed -n 's/^gtk-theme-name=//p' "$tmp/gtk3/settings.ini")
case $wrap in
  *-chroma-a|*-chroma-b) pass "gtk3 wrapper theme name ($wrap)" ;;
  *) bad "gtk3 wrapper theme name ($wrap)" ;;
esac
wcss="$tmp/themes/$wrap/gtk-3.0/gtk.css"
grep -q 'chroma:managed' "$wcss" 2>/dev/null && pass "wrapper carries managed block" || bad "wrapper carries managed block"
grep -q 'theme_bg_color #070412' "$wcss" 2>/dev/null && grep -q 'theme_base_color #0b0618' "$wcss" && pass "gtk3 wrapper bg" || bad "gtk3 wrapper bg"
if [[ -f $tmp/gtk3/gtk.css ]] && grep -q 'chroma:managed' "$tmp/gtk3/gtk.css"; then
  bad "wrapper mode leaves user gtk-3.0/gtk.css alone"
else
  pass "wrapper mode leaves user gtk-3.0/gtk.css alone"
fi

# Surfaces follow Omarchy's Qt palette: chrome (window, header bar, sidebar)
# on dark_background, content (view) on background, light and dark alike.
define() { sed -n "s/^@define-color $1 \(#[0-9a-f]*\);/\1/p" "$tmp/gtk4/gtk.css" | head -1; }
win_hex=$(define window_bg_color); view_hex=$(define view_bg_color)
side_hex=$(define sidebar_bg_color); head_hex=$(define headerbar_bg_color)
if [[ -n $win_hex && $side_hex == "$win_hex" && $head_hex == "$win_hex" && $view_hex != "$win_hex" ]]; then
  pass "surfaces follow Omarchy (chrome $win_hex, content $view_hex)"
else
  bad "surfaces follow Omarchy (window=$win_hex sidebar=$side_hex header=$head_hex view=$view_hex)"
fi
grep -q 'chroma:managed' "$tmp/gtk4/settings.ini" && pass "gtk4 settings.ini" || bad "gtk4 settings.ini"
[[ -f $tmp/state/state.json ]] && pass "state.json" || bad "state.json"

# Chroma themes nothing for root and must not touch it, even where sudo needs no password: a fake sudo that always
# succeeds must never be called.
mkdir -p "$tmp/fakebin"
printf '#!/bin/sh\necho "$@" >>"%s/sudo-calls"\nexit 0\n' "$tmp" >"$tmp/fakebin/sudo"
chmod +x "$tmp/fakebin/sudo"
PATH="$tmp/fakebin:$PATH" "$here/bin/chroma-apply" --no-restart >/dev/null 2>&1
[[ ! -e $tmp/sudo-calls ]] && pass "applying never runs sudo" || bad "applying ran sudo ($(cat "$tmp/sudo-calls"))"

# Root steps: single commands through elevate, only from a terminal; no
# pkexec, no shell handed to sudo, no root script, and nothing new set up.
! grep -nE '\bpkexec\b' "$here/install.sh" "$here/uninstall.sh" "$here/bin/chroma-root-remove.sh" | grep -v '^[^:]*:[0-9]*:\s*#' | grep -vi 'BleachBit\|through pkexec\|never$\|never pkexec' | grep -q . \
  && pass "no pkexec" || bad "pkexec in install/uninstall"
! grep -nE 'elevate +(/bin/)?(ba)?sh\b|sudo[^#]*\b(bash|sh) -c' "$here/install.sh" "$here/uninstall.sh" "$here/bin/chroma-root-remove.sh" | grep -q . \
  && pass "no shell handed to sudo" || bad "a shell is handed to sudo"
[[ ! -e $here/bin/chroma-link-root ]] && pass "no script from your home runs as root" || bad "chroma-link-root is back"
[[ ! -e $here/bin/chroma-root-sync ]] \
  && ! grep -nE 'elevate (install|cp|ln|tee|mkdir)\b|systemctl (enable|start)' "$here/install.sh" "$here/uninstall.sh" "$here/bin/chroma-root-remove.sh" | grep -q . \
  && pass "nothing is set up for root, only removed" || bad "something is set up for root"
for f in install.sh uninstall.sh; do
  out=$(bash -c "$(sed -n '/^elevate() {/,/^}/p' "$here/$f"); elevate true; echo \$?" </dev/null 2>&1)
  [[ $out == 126 ]] && pass "$f: no terminal, no sudo" || bad "$f: elevate ran without a terminal ($out)"
done

# Idempotent re-apply (same palette → same wrapper, no rewrite)
out=$("$here/bin/chroma-apply" --no-restart --no-root)
echo "$out" | grep -q 'gtk4 unchanged' && pass "idempotent gtk4" || bad "idempotent gtk4 ($out)"
echo "$out" | grep -q "gtk3 wrapper $wrap unchanged" && pass "idempotent wrapper" || bad "idempotent wrapper ($out)"

# An empty Chroma-unique stub is safe to prune; a marked legacy file too.
: >"$CHROMA_QT_ENV_FILE"
"$here/bin/chroma-apply" --no-restart --no-root >/dev/null
[[ ! -e $CHROMA_QT_ENV_FILE ]] && pass "apply prunes empty environment.d stub" \
  || bad "apply leaves empty environment.d stub"
printf '# Managed by Chroma — legacy Qt override\nQT_QPA_PLATFORMTHEME=gtk3\n' >"$CHROMA_QT_ENV_FILE"
"$here/bin/chroma-apply" --no-restart --no-root >/dev/null
[[ ! -e $CHROMA_QT_ENV_FILE ]] && pass "apply removes owned environment.d file" \
  || bad "apply leaves owned environment.d file"

# Palette change rotates to the other wrapper name so GTK3/Qt reload live.
sed -i 's/background = "#0B0618"/background = "#0B0620"/' "$tmp/theme/colors.toml"
out=$("$here/bin/chroma-apply" --no-restart --no-root)
newwrap=$(sed -n 's/^gtk-theme-name=//p' "$tmp/gtk3/settings.ini")
if [[ $newwrap != "$wrap" ]]; then
  pass "wrapper rotation ($wrap → $newwrap)"
else
  bad "wrapper rotation did not change name ($newwrap)"
fi
grep -q 'theme_base_color #0b0620' "$tmp/themes/$newwrap/gtk-3.0/gtk.css" 2>/dev/null \
  && pass "rotated wrapper has new color" || bad "rotated wrapper has new color"

# Escape hatch keeps the old user-CSS bridge.
base=${wrap%-chroma-*}
out=$("$here/bin/chroma-apply" --no-restart --no-root --no-gtk-wrapper)
grep -q 'chroma:managed' "$tmp/gtk3/gtk.css" 2>/dev/null && pass "legacy css escape hatch" || bad "legacy css escape hatch"
grep -q "gtk-theme-name=$base" "$tmp/gtk3/settings.ini" \
  && pass "legacy css uses base theme" || bad "legacy css uses base theme ($base)"

# Revert restores the base theme before deleting generated wrappers.
# It must also respect environment.d ownership.
# A key the user adds to the marked file after apply must survive both the
# next apply and the revert, while Chroma's keys roll back to their originals.
printf 'gtk-show-unicode-menu=false\n' >>"$tmp/gtk4/settings.ini"
"$here/bin/chroma-apply" --no-restart --no-root >/dev/null
grep -q '^gtk-show-unicode-menu=false$' "$tmp/gtk4/settings.ini" \
  && pass "re-apply keeps later user setting" \
  || bad "re-apply dropped later user setting"
printf 'QT_QPA_PLATFORMTHEME=qt5ct\n' >"$CHROMA_QT_ENV_FILE"
"$here/bin/chroma-apply" --revert >/dev/null
[[ -f $tmp/gtk4/settings.ini ]] && grep -q '^gtk-enable-animations=false$' "$tmp/gtk4/settings.ini" \
  && pass "revert restores original gtk4 settings" \
  || bad "revert lost original gtk4 settings"
grep -q '^gtk-decoration-layout=menu:close$' "$tmp/gtk4/settings.ini" \
  && pass "revert keeps unrelated gtk4 setting" \
  || bad "revert dropped unrelated gtk4 setting"
grep -q '^gtk-show-unicode-menu=false$' "$tmp/gtk4/settings.ini" \
  && pass "revert keeps later user setting" \
  || bad "revert dropped later user setting"
grep -q '^gtk-theme-name=Adwaita$' "$tmp/gtk4/settings.ini" \
  && pass "revert restores original gtk theme" \
  || bad "revert did not restore original gtk theme"
grep -q '^gtk-font-name=Original 10$' "$tmp/gtk4/settings.ini" \
  && pass "revert restores original gtk font" \
  || bad "revert did not restore original gtk font"
grep -q '^gtk-application-prefer-dark-theme=' "$tmp/gtk4/settings.ini" \
  && bad "revert left Chroma-only prefer-dark key" \
  || pass "revert removes Chroma-only prefer-dark key"
grep -q '^# chroma:managed$' "$tmp/gtk4/settings.ini" \
  && bad "revert left settings.ini marker" \
  || pass "revert removes settings.ini marker"
[[ -f $CHROMA_QT_ENV_FILE ]] && grep -q 'qt5ct' "$CHROMA_QT_ENV_FILE" \
  && pass "revert keeps unowned environment.d file" \
  || bad "revert deleted an unowned environment.d file"
printf '# Managed by Chroma — legacy Qt override\n' >"$CHROMA_QT_ENV_FILE"
"$here/bin/chroma-apply" --revert >/dev/null
[[ ! -e $CHROMA_QT_ENV_FILE ]] && pass "revert removes owned environment.d file" \
  || bad "revert leaves owned environment.d file"
[[ ! -f $tmp/gtk4/gtk.css ]] || ! grep -q 'chroma:managed' "$tmp/gtk4/gtk.css" \
  && pass "revert strips gtk4 block" || bad "revert strips gtk4 block"
[[ ! -f $tmp/gtk3/gtk.css ]] || ! grep -q 'chroma:managed' "$tmp/gtk3/gtk.css" \
  && pass "revert strips legacy gtk3 block" || bad "revert strips legacy gtk3 block"
shopt -s nullglob
leftovers=("$tmp/themes"/*-chroma-*)
shopt -u nullglob
((${#leftovers[@]} == 0)) && pass "revert removes wrappers" || bad "revert leaves wrappers: ${leftovers[*]}"

# Success stays quiet on stderr, and the hook keeps the full run in last-run.
hookplugin="$tmp/hookplugin"
hookstate="$tmp/hookstate"
mkdir -p "$hookplugin/bin"
cp "$here/bin/chroma-bounded-run" "$hookplugin/bin/"
cat >"$hookplugin/bin/chroma-apply" <<'PY'
print("chroma: Fixture (dark), gtk4 updated")
PY
hook_err=$(CHROMA_PLUGIN_DIR="$hookplugin" XDG_STATE_HOME="$hookstate" \
  bash "$here/omarchy/theme-set-hook" 2>&1 >/dev/null)
[[ -z $hook_err ]] \
  && pass "hook stays quiet on success" \
  || bad "hook stays quiet on success ($hook_err)"
grep -q 'gtk4 updated' "$hookstate/omarchy/chroma/last-run" 2>/dev/null \
  && pass "hook keeps full run in last-run" \
  || bad "hook keeps full run in last-run"
[[ ! -e $hookstate/omarchy/chroma/last-hook-error ]] \
  && pass "hook leaves no error on success" \
  || bad "hook writes last-hook-error on success"

# Failures still land in last-hook-error and stay off stderr.
failplugin="$tmp/failplugin"
failstate="$tmp/failstate"
mkdir -p "$failplugin/bin"
cp "$here/bin/chroma-bounded-run" "$failplugin/bin/"
printf 'import sys\nprint("chroma: fixture failed")\nsys.exit(1)\n' \
  >"$failplugin/bin/chroma-apply"
fail_err=$(CHROMA_PLUGIN_DIR="$failplugin" XDG_STATE_HOME="$failstate" \
  bash "$here/omarchy/theme-set-hook" 2>&1 >/dev/null)
[[ -z $fail_err ]] && pass "hook stays quiet on failure" \
  || bad "hook prints on failure ($fail_err)"
grep -q 'fixture failed' "$failstate/omarchy/chroma/last-hook-error" 2>/dev/null \
  && pass "hook records failure in last-hook-error" \
  || bad "hook records failure in last-hook-error"

# The recurring hook path must bound the apply invocation itself, not just the
# startup installer. A noisy helper is capped producer-side, a stalled helper
# hits the deadline and is cleaned up, and cancelling the hook takes its
# apply process group with it.
noisyplugin="$tmp/noisyplugin"
noisystate="$tmp/noisystate"
mkdir -p "$noisyplugin/bin"
cp "$here/bin/chroma-bounded-run" "$noisyplugin/bin/"
cat >"$noisyplugin/bin/chroma-apply" <<'PY'
import sys
sys.stdout.write("x" * 100000 + "\n")
print("chroma: final hook line")
PY
CHROMA_PLUGIN_DIR="$noisyplugin" XDG_STATE_HOME="$noisystate" \
  CHROMA_HOOK_MAX_BYTES=400 bash "$here/omarchy/theme-set-hook" \
  >/dev/null 2>/dev/null
noisy_size=$(wc -c <"$noisystate/omarchy/chroma/last-run" 2>/dev/null || echo 0)
(( noisy_size <= 410 )) \
  && pass "hook caps noisy output (${noisy_size} bytes)" \
  || bad "hook kept unbounded output (${noisy_size} bytes)"
grep -q 'final hook line' "$noisystate/omarchy/chroma/last-run" 2>/dev/null \
  && pass "hook cap keeps the final line" \
  || bad "hook cap lost the final line"

stallplugin="$tmp/stallplugin"
stallstate="$tmp/stallstate"
mkdir -p "$stallplugin/bin"
cp "$here/bin/chroma-bounded-run" "$stallplugin/bin/"
cat >"$stallplugin/bin/chroma-apply" <<'PY'
import os, subprocess, sys
p = subprocess.Popen(["sleep", "30"])
with open(os.environ["STALL_PID"], "w") as f:
    f.write(str(p.pid))
sys.stdout.flush()
p.wait()
PY
start=$SECONDS
CHROMA_PLUGIN_DIR="$stallplugin" XDG_STATE_HOME="$stallstate" \
  CHROMA_HOOK_TIMEOUT=1 STALL_PID="$stallstate/pid" \
  bash "$here/omarchy/theme-set-hook" >/dev/null 2>/dev/null
hook_rc=$?
elapsed=$((SECONDS - start))
[[ $hook_rc == 0 ]] \
  && pass "hook stays non-fatal after a stall" \
  || bad "hook returned $hook_rc after a stall"
(( elapsed <= 10 )) \
  && pass "hook deadline enforced (${elapsed}s)" \
  || bad "hook deadline overrun (${elapsed}s)"
grep -q 'exceeded 1s' "$stallstate/omarchy/chroma/last-hook-error" 2>/dev/null \
  && pass "hook records the timeout in last-hook-error" \
  || bad "hook did not record the timeout"
stalled=$(cat "$stallstate/pid" 2>/dev/null || true)
if [[ -n $stalled ]] && kill -0 "$stalled" 2>/dev/null; then
  bad "hook left stalled descendant $stalled"
else
  pass "hook cleans up stalled descendants"
fi

cancelplugin="$tmp/cancelplugin"
cancelstate="$tmp/cancelstate"
mkdir -p "$cancelplugin/bin"
cp "$here/bin/chroma-bounded-run" "$cancelplugin/bin/"
cat >"$cancelplugin/bin/chroma-apply" <<'PY'
import os, subprocess
p = subprocess.Popen(["sleep", "30"])
with open(os.environ["APPLY_PID"], "w") as f:
    f.write(str(os.getpid()))
with open(os.environ["STALL_PID"], "w") as f:
    f.write(str(p.pid))
p.wait()
PY
CHROMA_PLUGIN_DIR="$cancelplugin" XDG_STATE_HOME="$cancelstate" \
  APPLY_PID="$cancelstate/apply.pid" STALL_PID="$cancelstate/pid" \
  bash "$here/omarchy/theme-set-hook" >/dev/null 2>/dev/null &
hookpid=$!
for _ in $(seq 1 50); do
  if [[ -s $cancelstate/apply.pid && -s $cancelstate/pid ]]; then
    break
  fi
  sleep 0.1
done
kill -TERM "$hookpid" 2>/dev/null || true
wait "$hookpid" 2>/dev/null || true
sleep 0.3
for name in apply pid; do
  pid=$(cat "$cancelstate/$name.pid" 2>/dev/null || true)
  if [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null; then
    bad "hook: $name survived cancellation"
  else
    pass "hook: $name cleaned up on cancellation"
  fi
done


# Failure paths: the pre-Chroma INI snapshot must reach state.json before the
# first settings.ini is replaced, and a snapshot that cannot be persisted must
# leave both INIs untouched. Cover both immediate revert and a later retry.
make_ini_fixture() {
  local f
  f=$(mktemp -d)
  mkdir -p "$f/theme" "$f/gtk4css" "$f/gtk3css" "$f/gtk4ini" "$f/gtk3ini" \
    "$f/state" "$f/themes"
  cp "$tmp/theme/colors.toml" "$f/theme/colors.toml"
  for d in gtk4ini gtk3ini; do
    cat >"$f/$d/settings.ini" <<'EOF'
[Settings]
gtk-enable-animations=false
gtk-theme-name=Original
gtk-font-name=Original 10
EOF
  done
  printf '%s\n' "$f"
}

apply_ini_fixture() {
  local f=$1
  shift
  CHROMA_THEME_DIR="$f/theme" \
  CHROMA_GTK4_CSS="$f/gtk4css/gtk.css" \
  CHROMA_GTK3_CSS="$f/gtk3css/gtk.css" \
  CHROMA_GTK4_INI="$f/gtk4ini/settings.ini" \
  CHROMA_GTK3_INI="$f/gtk3ini/settings.ini" \
  CHROMA_STATE_DIR="$f/state" \
  CHROMA_THEMES_DIR="$f/themes" \
  CHROMA_QT_ENV_FILE="$f/environment.d/99-chroma-qt.conf" \
  "$here/bin/chroma-apply" --no-restart --no-root "$@"
}

for mode in revert retry absent; do
  f=$(make_ini_fixture)
  if [[ $mode == absent ]]; then
    rm -f "$f/gtk4ini/settings.ini" "$f/gtk3ini/settings.ini"
  fi
  chmod 0555 "$f/gtk3ini"
  if apply_ini_fixture "$f" >/dev/null 2>&1; then
    bad "INI failure-path ($mode): apply unexpectedly succeeded"
  else
    pass "INI failure-path ($mode): apply fails after gtk4 INI write"
  fi
  if python3 - "$f/state/state.json" "$mode" "$f/gtk4ini/settings.ini" "$f/gtk3ini/settings.ini" <<'PY'
import json, sys
state = json.load(open(sys.argv[1]))
expect = sys.argv[2] != "absent"
for path in sys.argv[3:]:
    rec = state["settings_ini"][path]
    assert rec["existed"] is expect, path
    if expect:
        assert rec["keys"]["gtk-theme-name"] == "Original", path
        assert rec["keys"]["gtk-font-name"] == "Original 10", path
    else:
        assert all(value is None for value in rec["keys"].values()), path
PY
  then
    pass "INI failure-path ($mode): snapshot persisted before first write"
  else
    bad "INI failure-path ($mode): snapshot missing/incomplete"
  fi
  chmod 0755 "$f/gtk3ini"
  if [[ $mode == retry ]]; then
    if apply_ini_fixture "$f" >/dev/null 2>&1; then
      pass "INI failure-path ($mode): retry applies"
    else
      bad "INI failure-path ($mode): retry failed"
    fi
  fi
  apply_ini_fixture "$f" --revert >/dev/null 2>&1 || true
  for d in gtk4ini gtk3ini; do
    ini="$f/$d/settings.ini"
    if [[ $mode == absent ]]; then
      [[ ! -e $ini ]] \
        && pass "INI failure-path ($mode): $d stays absent" \
        || bad "INI failure-path ($mode): $d was left behind"
      continue
    fi
    grep -q '^gtk-theme-name=Original$' "$ini" \
      && pass "INI failure-path ($mode): $d original theme restored" \
      || bad "INI failure-path ($mode): $d original theme not restored"
    grep -q '^gtk-font-name=Original 10$' "$ini" \
      && pass "INI failure-path ($mode): $d original font restored" \
      || bad "INI failure-path ($mode): $d original font not restored"
    grep -q '^gtk-enable-animations=false$' "$ini" \
      && pass "INI failure-path ($mode): $d unrelated key kept" \
      || bad "INI failure-path ($mode): $d unrelated key lost"
    grep -q '^# chroma:managed$' "$ini" \
      && bad "INI failure-path ($mode): $d marker left" \
      || pass "INI failure-path ($mode): $d marker removed"
  done
  rm -rf "$f"
done

# A snapshot that cannot be written must not be followed by an INI replacement.
f=$(make_ini_fixture)
chmod 0555 "$f/state"
if apply_ini_fixture "$f" >/dev/null 2>&1; then
  pass "INI snapshot failure: apply continues"
else
  bad "INI snapshot failure: apply aborted"
fi
chmod 0755 "$f/state"
for d in gtk4ini gtk3ini; do
  ini="$f/$d/settings.ini"
  grep -q '^# chroma:managed$' "$ini" \
    && bad "INI snapshot failure: $d was modified" \
    || pass "INI snapshot failure: $d left unchanged"
  grep -q '^gtk-theme-name=Original$' "$ini" \
    && pass "INI snapshot failure: $d original theme kept" \
    || bad "INI snapshot failure: $d original theme lost"
done
rm -rf "$f"

# The startup installer wrapper must bound the whole operation, clean up
# descendants on expiry, and keep captured stderr small. Service.qml runs the
# wrapper instead of install.sh directly.
boot=$(mktemp -d)
mkdir -p "$boot/bin"
cp "$here/bin/chroma-boot-install" "$boot/bin/"
cat >"$boot/install.sh" <<'EOF'
#!/bin/bash
head -c 100000 /dev/zero | tr '\0' 'x' >&2
sleep 30 &
echo "$!" >"$STALL_PID"
wait
EOF
chmod 755 "$boot/install.sh"
start=$SECONDS
if CHROMA_BOOT_TIMEOUT=1 STALL_PID="$boot/pid" \
  bash "$boot/bin/chroma-boot-install" >/dev/null 2>"$boot/err"; then
  bad "boot installer: stalled child did not time out"
else
  rc=$?
  elapsed=$((SECONDS - start))
  [[ $rc == 124 ]] \
    && pass "boot installer: stalled child exits 124" \
    || bad "boot installer: stalled child exited $rc"
  (( elapsed <= 10 )) \
    && pass "boot installer: deadline enforced (${elapsed}s)" \
    || bad "boot installer: deadline overrun (${elapsed}s)"
  stalled=$(cat "$boot/pid" 2>/dev/null || true)
  if [[ -n $stalled ]] && kill -0 "$stalled" 2>/dev/null; then
    bad "boot installer: descendant $stalled survived"
  else
    pass "boot installer: descendants cleaned up"
  fi
  tail -c 400 "$boot/err" | grep -q 'exceeded 1s' \
    && pass "boot installer: timeout notice survives a noisy child" \
    || bad "boot installer: timeout notice was truncated"
fi

# Cancelling the wrapper (not just reaching the deadline) must also signal and
# reap the installer group.
cat >"$boot/install.sh" <<'EOF'
#!/bin/bash
sleep 30 &
echo "$$" >"$INSTALLER_PID"
echo "$!" >"$STALL_PID"
wait
EOF
chmod 755 "$boot/install.sh"
INSTALLER_PID="$boot/installer.pid" STALL_PID="$boot/pid" \
  bash "$boot/bin/chroma-boot-install" >/dev/null 2>/dev/null &
wrapper=$!
for _ in $(seq 1 50); do
  if [[ -s $boot/installer.pid && -s $boot/pid ]]; then
    break
  fi
  sleep 0.1
done
kill -TERM "$wrapper" 2>/dev/null || true
wait "$wrapper" 2>/dev/null || true
sleep 0.3
for name in installer pid; do
  pid=$(cat "$boot/$name" 2>/dev/null || true)
  if [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null; then
    bad "boot installer: $name survived cancellation"
  else
    pass "boot installer: $name cleaned up on cancellation"
  fi
done

# A descendant can outlive the installer leader while staying in its process
# group; cleanup must signal the group, not just probe the leader PID.
cat >"$boot/install.sh" <<'EOF'
#!/bin/bash
sleep 30 &
echo "$!" >"$STALL_PID"
exit 0
EOF
chmod 755 "$boot/install.sh"
start=$SECONDS
if CHROMA_BOOT_TIMEOUT=10 STALL_PID="$boot/pid" \
  bash "$boot/bin/chroma-boot-install" >/dev/null 2>"$boot/err3"; then
  pass "boot installer: leader exit returns success"
else
  bad "boot installer: leader exit returned failure"
fi
elapsed=$((SECONDS - start))
(( elapsed <= 5 )) \
  && pass "boot installer: leader exit returns promptly (${elapsed}s)" \
  || bad "boot installer: leader exit hung (${elapsed}s)"
sleep 0.2
orphan=$(cat "$boot/pid" 2>/dev/null || true)
if [[ -n $orphan ]] && kill -0 "$orphan" 2>/dev/null; then
  bad "boot installer: descendant $orphan survived leader exit"
else
  pass "boot installer: descendant cleaned up after leader exit"
fi

cat >"$boot/install.sh" <<'EOF'
#!/bin/bash
head -c 100000 /dev/zero | tr '\0' 'x' >&2
echo "final line" >&2
EOF
if CHROMA_BOOT_TIMEOUT=10 bash "$boot/bin/chroma-boot-install" >/dev/null 2>"$boot/err2"; then
  size=$(wc -c <"$boot/err2")
  (( size <= 400 )) \
    && pass "boot installer: stderr bounded to ${size} bytes" \
    || bad "boot installer: stderr grew to ${size} bytes"
  grep -q 'final line' "$boot/err2" \
    && pass "boot installer: keeps the last stderr line" \
    || bad "boot installer: lost the last stderr line"
else
  bad "boot installer: noisy child failed"
fi

cat >"$boot/install.sh" <<'EOF'
#!/bin/bash
echo "boom" >&2
exit 7
EOF
if CHROMA_BOOT_TIMEOUT=10 bash "$boot/bin/chroma-boot-install" >/dev/null 2>/dev/null; then
  bad "boot installer: child exit status swallowed"
else
  [[ $? == 7 ]] \
    && pass "boot installer: child exit status propagated" \
    || bad "boot installer: child exit status changed"
fi
rm -rf "$boot"

# Validate manifest against omarchy if available
if command -v omarchy >/dev/null 2>&1; then
  if omarchy plugin validate "$here" >/dev/null 2>&1; then
    pass "omarchy plugin validate"
  else
    bad "omarchy plugin validate"
  fi
fi

# Readability across every stock theme (shape check; no Catppuccin GTK port to
# compare against). Uses the real Omarchy themes, not the fixture.
real_themes="${CHROMA_REAL_OMARCHY:-/usr/share/omarchy}/themes"
if [[ -d $real_themes ]]; then
  if out=$(python3 "$here/tests/contrast.py" "$here/bin/chroma-apply" "$real_themes" 2>&1); then
    pass "every stock theme keeps GTK text readable ($(grep -c '^ok' <<<"$out") themes, 4.5:1)"
  else
    grep '^FAIL' <<<"$out" || printf '%s\n' "$out" | tail -5
    bad "GTK text contrast"
  fi
else
  printf 'skip GTK text contrast (no Omarchy themes at %s)\n' "$real_themes"
fi

# GTK and Qt look alike: Chroma's GTK roles against Omarchy's Qt template.
real_root="${CHROMA_REAL_OMARCHY:-/usr/share/omarchy}"
if [[ -f $real_root/default/themed/qtengine.colors.tpl ]]; then
  if out=$(python3 "$here/tests/qt_parity.py" "$here/bin/chroma-apply" "$real_root" 2>&1); then
    pass "GTK matches Omarchy's Qt colors in every stock theme, and its font ($(grep -c '^ok' <<<"$out") checks)"
  else
    grep '^FAIL' <<<"$out" || printf '%s\n' "$out" | tail -5
    bad "GTK and Qt colors"
  fi
else
  printf 'skip GTK/Qt parity (no Qt template at %s)\n' "$real_root"
fi

# Omarchy's Glassy windows mode appends its own marked @import block to the
# same gtk-4.0/gtk.css. Apply and revert must leave it exactly as it is.
"$here/bin/chroma-apply" --no-restart --no-root >/dev/null
glass_block=$'/* omarchy-glass begin */\n@import url("file:///usr/share/omarchy/default/gtk/glass.css");\n/* omarchy-glass end */'
printf '%s\n' "$glass_block" >>"$CHROMA_GTK4_CSS"
"$here/bin/chroma-apply" --no-restart --no-root >/dev/null
grep -qF 'omarchy-glass begin' "$CHROMA_GTK4_CSS" && grep -qF 'default/gtk/glass.css' "$CHROMA_GTK4_CSS" \
  && pass "apply keeps Omarchy's glass block" || bad "apply dropped Omarchy's glass block"
"$here/bin/chroma-apply" --revert >/dev/null
if [[ "$(cat "$CHROMA_GTK4_CSS")" == *"$glass_block"* ]] && ! grep -q 'chroma:managed' "$CHROMA_GTK4_CSS"; then
  pass "revert removes only Chroma's block, glass block intact"
else
  bad "revert damaged Omarchy's glass block"
fi
"$here/bin/chroma-apply" --no-restart --no-root >/dev/null

# gtk4-live-css detection: reported only when the package is installed.
out=$("$here/bin/chroma-apply" --no-restart --no-root)
if [[ $out != *"(live)"* ]]; then pass "gtk4 not reported live on stock gtk4"; else bad "gtk4 reported live without gtk4-live-css"; fi
mkdir -p "$CHROMA_PACMAN_DB/gtk4-live-css-1:4.24.2-1.1"
out=$("$here/bin/chroma-apply" --no-restart --no-root)
if [[ $out == *"(live)"* ]]; then pass "gtk4 reported live with gtk4-live-css"; else bad "gtk4-live-css not detected: $out"; fi
rm -rf "$CHROMA_PACMAN_DB/gtk4-live-css-1:4.24.2-1.1"

# Hook ownership: a foreign file named `chroma` must never be replaced or removed
# as if it were ours.
[[ $(grep -c 'chroma:managed-hook' "$here/omarchy/theme-set-hook") -eq 1 ]] \
  && pass "hook ownership marker" || bad "hook ownership marker missing"
grep -q 'hook_is_ours' "$here/install.sh" "$here/uninstall.sh" \
  && pass "hook ownership checks wired" || bad "hook ownership checks missing"

# chroma-gtk4-live: same root rules; the update hook only acts once it's on,
# and never asks sudo without a terminal.
g="$here/bin/chroma-gtk4-live"
! grep -nE '\bpkexec\b|elevate +(/bin/)?(ba)?sh\b|sudo[^#]*\b(bash|sh) -c|pacman[^#]*-S[a-z]*u' "$g" | grep -v '^[0-9]*:\s*#' | grep -q . \
  && pass "gtk4-live: no pkexec, no shell to sudo, no -Syu" || bad "gtk4-live: root rule broken"
out=$(bash -c "$(sed -n '/^elevate() {/,/^}/p' "$g"); elevate true; echo \$?" </dev/null 2>&1)
[[ $out == 126 ]] && pass "gtk4-live: no terminal, no sudo" || bad "gtk4-live: elevate ran without a terminal ($out)"
gh="$tmp/gtk4home"; mkdir -p "$gh" "$tmp/gtk4bin"
printf '#!/bin/sh\necho "$@" >>"%s/gtk4-pacman"\ncase "$1" in -Si) echo "Version         : 1:9.9.9-1";; -Q) echo "gtk4-live-css 1:4.0.0-1";; esac\n' "$tmp" >"$tmp/gtk4bin/pacman"
printf '#!/bin/sh\necho "$@" >>"%s/gtk4-sudo"\nexit 0\n' "$tmp" >"$tmp/gtk4bin/sudo"
# The uninstaller below turns the plugin off: never the one on this desktop.
for c in omarchy omarchy-shell systemctl gsettings; do printf '#!/bin/sh\nexit 0\n' >"$tmp/gtk4bin/$c"; chmod +x "$tmp/gtk4bin/$c"; done
chmod +x "$tmp/gtk4bin/pacman" "$tmp/gtk4bin/sudo"
HOME=$gh XDG_CONFIG_HOME=$gh/.config XDG_CACHE_HOME=$gh/.cache PATH="$tmp/gtk4bin:$PATH" "$g" sync </dev/null >/dev/null 2>&1
v=$(HOME=$gh XDG_CONFIG_HOME=$gh/.config PATH="$tmp/gtk4bin:$PATH" "$g" status | awk '/^channel/ {print $3}')
[[ $v == 1:9.9.9-1 ]] && pass "gtk4-live: reads the epoch:version" || bad "gtk4-live: channel version read as '$v'"
[[ ! -e $gh/.cache/chroma && ! -e $tmp/gtk4-sudo ]] && pass "gtk4-live: sync does nothing until it's on" || bad "gtk4-live: sync acted without the hook"
hk="$gh/.config/omarchy/hooks/post-update.d/chroma-gtk4-live"; mkdir -p "${hk%/*}"
printf '#!/bin/bash\n"%s" sync\n' "$g" >"$hk"
HOME=$gh XDG_CONFIG_HOME=$gh/.config PATH="$tmp/gtk4bin:$PATH" bash "$here/uninstall.sh" </dev/null >/dev/null 2>&1
[[ ! -e $hk && ! -e $tmp/gtk4-sudo ]] && pass "uninstall drops the gtk4 hook, no sudo without a terminal" || bad "uninstall: gtk4 hook left or sudo asked"

grep -q 'src/arch" checkout -q --detach "$recipe"' "$g" \
  && pass "gtk4-live: a first build has the recipe's files checked out" || bad "gtk4-live: a first build has no PKGBUILD"

# Upgrades from a Chroma that themed root apps, as the quiet start-up sees
# them: the user-run XSETTINGS relay goes, a stranger's unit stays, and what's
# left in root's folders brings up a notification (once), never sudo.
ug="$tmp/upgrade"; ub="$tmp/upbin"; xu="$ug/.config/systemd/user/chroma-xsettingsd.service"
mkdir -p "$ub" "$ug/.local/state/omarchy/chroma" "$ug/.config/chroma" "${xu%/*}" "$ug/run"
for c in systemctl sudo omarchy-notification-send omarchy gsettings; do
  printf '#!/bin/sh\necho "%s $*" >>"%s/up-calls"\nexit 0\n' "$c" "$tmp" >"$ub/$c"; chmod +x "$ub/$c"
done
touch "$ug/.local/state/omarchy/chroma/root-linked" "$ug/.config/chroma/xsettingsd.conf"
printf '# chroma:managed\n[Service]\n' >"$xu"
upgrade() { env -u XDG_CONFIG_HOME -u XDG_STATE_HOME HOME="$ug" XDG_RUNTIME_DIR="$ug/run" \
  CHROMA_NO_GSETTINGS=1 PATH="$ub:$PATH" bash "$here/install.sh" --quiet </dev/null >/dev/null 2>&1; }
upgrade
[[ ! -e $xu && ! -e $ug/.config/chroma/xsettingsd.conf ]] && grep -q 'disable --now chroma-xsettingsd' "$tmp/up-calls" \
  && pass "upgrade: the XSETTINGS relay is stopped and removed" || bad "upgrade: the XSETTINGS relay is left"
upgrade
[[ $(grep -c "^omarchy-notification-send .*-u critical .*linked root's" "$tmp/up-calls") == 1 ]] \
  && pass "upgrade: old root links ask to be removed, once" || bad "upgrade: old root links go unmentioned"
rm -f "$ug/.local/state/omarchy/chroma/root-linked" "$ug/run/omarchy-chroma/root-remove-reminded"
touch "$ug/.local/state/omarchy/chroma/root-synced"; upgrade; upgrade
[[ $(grep -c '^omarchy-notification-send .*-u normal .*paused.*no longer themes' "$tmp/up-calls") == 1 ]] \
  && pass "upgrade: old root copies ask to be removed, once" || bad "upgrade: old root copies go unmentioned"
rm -f "$ug/.local/state/omarchy/chroma/root-synced" "$ug/run/omarchy-chroma/root-remove-reminded"; upgrade
[[ $(grep -c '^omarchy-notification-send ' "$tmp/up-calls") == 2 ]] \
  && pass "no root leftovers, no notification" || bad "asked for a password with nothing to remove"
# Paused while anything for root is left: chroma-apply is what paints, for the
# hook and the installer alike, and it writes nothing until the clean-up is done.
pz="$tmp/paused"
paused() { env HOME="$pz" CHROMA_STATE_DIR="$pz/state" CHROMA_THEME_DIR="$CHROMA_THEME_DIR" CHROMA_ROOT_UNIT="$pz/unit" \
  CHROMA_GTK3_CSS="$pz/3/gtk.css" CHROMA_GTK4_CSS="$pz/4/gtk.css" CHROMA_GTK3_INI="$pz/3/settings.ini" \
  CHROMA_GTK4_INI="$pz/4/settings.ini" CHROMA_THEMES_DIR="$pz/themes" CHROMA_NO_GSETTINGS=1 \
  "$here/bin/chroma-apply" --no-restart >/dev/null 2>&1; }
for m in root-linked root-synced root-teardown-pending unit; do
  rm -rf "$pz"; mkdir -p "$pz/state"
  if [[ $m == unit ]]; then printf '[Path]\nPathChanged=%s/.config/gtk-3.0/settings.ini\n' "$pz" >"$pz/unit"; else touch "$pz/state/$m"; fi
  rc=0; paused || rc=$?
  [[ $rc == 4 && ! -e $pz/3 && ! -e $pz/4 && ! -e $pz/themes && ! -e $pz/state/state.json ]] \
    && pass "paused while $m is left: nothing painted" || bad "painted with $m left (exit $rc)"
done
rm -f "$pz/unit"; paused && [[ -e $pz/4/gtk.css ]] \
  && pass "paints again once the clean-up is done" || bad "still paused after the clean-up"
printf '[Path]\nPathChanged=/home/someone-else/.config/x\n' >"$pz/unit"; paused \
  && pass "another account's root setup doesn't pause yours" || bad "paused by another account's setup"
# From a terminal, install.sh that can't finish the clean-up says so and paints nothing.
rm -f "$tmp/up-calls.t"; touch "$ug/.local/state/omarchy/chroma/root-linked"; rm -rf "$ug/.config/gtk-4.0"
out=$(env -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u CHROMA_STATE_DIR HOME="$ug" XDG_RUNTIME_DIR="$ug/run" \
  CHROMA_NO_GSETTINGS=1 PATH="$ub:$PATH" bash "$here/install.sh" </dev/null 2>&1) && rc=0 || rc=$?
[[ $rc == 1 && $out == *"NOT finished"* && ! -e $ug/.config/gtk-4.0/gtk.css ]] \
  && pass "install.sh: an unfinished clean-up fails and paints nothing" || bad "install.sh carried on (exit $rc)"
rm -f "$ug/.local/state/omarchy/chroma/root-linked"
! grep -q '^sudo ' "$tmp/up-calls" && pass "upgrade: the quiet start-up never runs sudo" || bad "upgrade: quiet start-up ran sudo"
printf '[Service]\n' >"$xu"; upgrade
[[ -e $xu ]] && pass "upgrade: a unit that isn't Chroma's stays" || bad "upgrade: removed someone else's unit"
! grep -rqi 'xsettingsd -c' "$here/install.sh" "$here/bin" \
  && pass "no XSETTINGS relay for root apps" || bad "an XSETTINGS relay is back"

python3 "$here/tests/atomic_write_links.py" "$here/tools/omakit.py" >/dev/null \
  && pass "omakit atomic_write: links kept, permissions kept" || bad "omakit atomic_write keeps links and permissions"

# The family update notice (the same file in every plugin): opt-in, own hooks only.
if bash "$here/tests/update-notice.sh" >"$tmp/update-notice.log" 2>&1; then
  pass "update notice: opt-in, leaves other hooks alone"
else
  cat "$tmp/update-notice.log"; bad "update notice"
fi

if (( fail )); then
  echo "chroma check: FAILED"
  exit 1
fi
echo "chroma check: all good"
exit 0
