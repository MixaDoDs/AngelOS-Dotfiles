#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")/../.." && pwd)"
QS="$(command -v quickshell || true)"
LIB="${LD_LIBRARY_PATH:-}" QML="${QML_IMPORT_PATH:-}"
if [[ ! -x /usr/bin/quickshell && -x "$HOME/.local/opt/quickshell/usr/bin/quickshell" ]]; then
  QS="$HOME/.local/opt/quickshell/usr/bin/quickshell"
  LIB="$HOME/.local/opt/quickshell/usr/lib${LIB:+:$LIB}"
  QML="$HOME/.local/opt/quickshell/usr/lib/qt6/qml${QML:+:$QML}"
fi
[[ -x "$QS" ]] || { echo "quickshell not found"; exit 77; }
T="$(mktemp -d /tmp/aos-snap.XXXXXX)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home/.config/angelos" "$T/home/.config/niri/cfg" "$T/root" "$T/rt"
chmod 700 "$T/rt"
for f in "$DIR"/*; do [[ "${f##*/}" == shell.qml ]] || ln -s "$f" "$T/root/"; done
cp "$DIR/tests/desktop10/SnapDriver.qml" "$T/root/shell.qml"
printf '{"setup":{"complete":true},"stream":{"auto":false},"updates":{"autoCheck":false}}\n' > "$T/home/.config/angelos/settings.json"
printf 'include "cfg/keybinds.kdl"\n' > "$T/home/.config/niri/config.kdl"
log="${ANGELOS_TEST_LOG:-$T/log}"
env -i PATH="$PATH" HOME="$T/home" LANG=C.UTF-8 XDG_RUNTIME_DIR="$T/rt" \
  QT_QPA_PLATFORM=offscreen LD_LIBRARY_PATH="$LIB" QML_IMPORT_PATH="$QML" \
  QS_NO_RELOAD_POPUP=1 QS_DISABLE_CRASH_HANDLER=1 \
  timeout 12 "$QS" -p "$T/root" > "$log" 2>&1 || { cat "$log"; exit 1; }
rg 'TEST ' "$log"
! rg 'TypeError|ReferenceError|Binding loop' "$log" || exit 1
[[ "$(rg -c 'TEST .* PASS' "$log")" == 10 ]] && ! rg 'TEST .* FAIL' "$log"
