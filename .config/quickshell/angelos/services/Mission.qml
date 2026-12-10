pragma Singleton

import QtQuick
import Quickshell

// Mission Control (Mod+W, `angelos open mission`, modules/mission): the windows of a monitor's desk
// laid out side by side, its desks in a strip on top. Open on one screen at a time: the one of the
// bar that asked (open(screen), the Golden Gate menu bar's desks and button), else the focused one.
Singleton {
    id: root

    // angel-niri: the screen's windows are not drawn while Mission Control is up (its layer
    // namespace, set-hide-windows-layer) — the desktop under the cards, as on a Mac; stock niri
    // and an older angel-niri answer Err, and the windows stay under them, dimmed
    property bool desktopUnder: false
    function _hideWindows() {
        if (Niri.nativeMinimize)
            Niri.request({
                "Action": {
                    "SetHideWindowsLayer": {
                        "namespace": "angelos-mission",
                        "on": true
                    }
                }
            }, (ok, err) => root.desktopUnder = !err, true);
    }
    Component.onCompleted: _hideWindows()
    Connections {
        target: Niri
        function onMinimizeProbedChanged() {
            root._hideWindows();
        }
    }

    property bool shown: false
    property string screenName: ""
    readonly property Desktop10Desks desktop10Desks: Desktop10Desks {
        niri: Niri
        minimized: Minimize
    }
    onShownChanged: if (shown)
        Achievements.note("explore", "mission")
    // asked to close: the window plays its way out, then calls close()
    property bool leaveAsked: false
    // on `screen` (a bar's own screen), else the focused one
    function open(screen) {
        screenName = screen || Niri.focusedOutput || "";
        leaveAsked = false;
        shown = true;
    }
    function close() {
        shown = false;
        leaveAsked = false;
    }
    function toggle(screen) {
        if (shown)
            leaveAsked = true;
        else
            open(screen);
    }
}
