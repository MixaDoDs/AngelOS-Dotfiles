#!/usr/bin/env bash
# Offscreen shell UI using an isolated profile and simulated workspace events.
set -euo pipefail
DIR="$(cd "${1:-"$(dirname "$0")/../.."}" && pwd)"
QS="$(command -v quickshell)"
LIB="${LD_LIBRARY_PATH:-}" QML="${QML_IMPORT_PATH:-}"
if [[ ! -x /usr/bin/quickshell && -x "$HOME/.local/opt/quickshell/usr/bin/quickshell" ]]; then
    QS="$HOME/.local/opt/quickshell/usr/bin/quickshell"
    LIB="$HOME/.local/opt/quickshell/usr/lib${LIB:+:$LIB}"
    QML="$HOME/.local/opt/quickshell/usr/lib/qt6/qml${QML:+:$QML}"
fi
T="$(mktemp -d /tmp/aos-d10-ui.XXXXXX)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/root" "$T/home/.config/angelos" "$T/rt"
chmod 700 "$T/rt"
for f in "$DIR"/*; do
    [[ "${f##*/}" == shell.qml ]] || ln -s "$f" "$T/root/"
done
cp "$DIR/tests/desktop10-shell/Driver.qml" "$T/root/shell.qml"
cat > "$T/home/.config/angelos/settings.json" <<'JSON'
{"setup":{"complete":true},"appearance":{"language":"ru"},"bar":{"startStyle":"classic","edge":"left","allWindows":true,"taskPinned":["org.example.Editor"],"startPrefs":{"tiles":{"scale":140}}}}
JSON
# Quickshell's UI runs without layer-shell or a session bus on the build host.
env -i HOME="$T/home" PATH="$PATH" USER=angel LANG=C.UTF-8 XDG_RUNTIME_DIR="$T/rt" \
    QT_QPA_PLATFORM=offscreen LD_LIBRARY_PATH="$LIB" QML_IMPORT_PATH="$QML" QS_DISABLE_CRASH_HANDLER=1 QS_NO_RELOAD_POPUP=1 \
    ANGELOS_DEV=1 ANGELOS_TEST=1 ANGELOS_TEST_SHOTS="${ANGELOS_TEST_SHOTS:-}" \
    timeout 20 "$QS" -p "$T/root" > "$T/log" 2>&1 || { cat "$T/log"; exit 1; }
rg 'DESKTOP10 (PASS|FAIL)' "$T/log"
if rg -q 'DESKTOP10 FAIL' "$T/log"; then exit 1; fi
rg -q 'DESKTOP10 DONE' "$T/log"
