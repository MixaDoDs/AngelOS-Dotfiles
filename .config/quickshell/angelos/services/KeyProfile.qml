pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Every theme has its own niri keys (scripts/keyprofile.py): the pixel theme angelOS's own,
// Golden Gate the Mac ones (⌘Q ⌘H ⌘M ⌘Tab …, tiling on Super+Alt), both the common file.
// The profile follows the theme — Settings, the setup wizard, `angelos skin`, the debug
// panel all just set Config.settingsUi.skin — in one step: the selector cfg/keybinds.kdl is
// validated with niri and swapped by a rename, rolled back if niri refuses it, so there is
// never a moment with half of one theme's keys and half of the other's. "Mac keys" off
// (Config.mac.keys, offered, never imposed) keeps Golden Gate on the pixel profile.
// Leaving Golden Gate also brings back what only it can hold away: minimized and hidden
// windows come to the desktop in front (services/Minimize).
Singleton {
    id: root

    readonly property bool live: Config.ready && !Config.readOnly && !Shell.dev && Quickshell.env("ANGELOS_TEST") !== "1"
    readonly property string want: profileFor(Config.settingsUi.skin)
    property string profile: ""             // the one in front (keyprofile.py status)
    property string error: ""
    property string pendingSkin: ""
    readonly property bool busy: switcher.running || pendingSkin !== ""
    Binding {
        target: Config
        property: "desktop10Ready"
        value: root.profile === "desktop10" && Niri.desktop10Supported
    }

    function profileFor(skin) {
        return skin === "desktop10" ? skin : skin === "goldengate" && Config.mac.keys ? "macos" : "pixel";
    }

    function desktop10Error() {
        return I18n.t("Для «Рабочего стола 10» нужен angel-niri с поддержкой его оконных действий.",
                      "Desktop 10 needs an angel-niri build with its window actions.");
    }

    function refuse(reason) {
        error = reason;
        console.warn("angelOS keys:", reason);
        Quickshell.execDetached(["notify-send", "-a", "angelOS", "-i", "dialog-warning",
            I18n.t("Профиль горячих клавиш не переключился", "The shortcut profile did not switch"), reason.slice(-300)]);
    }

    function selectSkin(skin) {
        if (busy)
            return I18n.t("Профиль ещё переключается", "The profile is still switching");
        if (skin === Config.settingsUi.skin && profile === profileFor(skin))
            return "ok";
        if (skin === "desktop10" && !Niri.desktop10Supported) {
            refuse(desktop10Error());
            return error;
        }
        pendingSkin = skin;
        apply(profileFor(skin));
        return "pending";
    }

    function restorePreviousSkin() {
        const previous = Config.settingsUi.desktop10PreviousSkin;
        Config.settingsUi.skin = previous !== "desktop10" && GoldenGate.skins.includes(previous) ? previous : "classic";
    }

    function sync() {
        if (want === "desktop10" && !Niri.desktop10Supported) {
            if (Niri.available && !Niri.desktop10Probed)
                return;
            refuse(desktop10Error());
            restorePreviousSkin();
            return;
        }
        if (profile !== want)
            apply(want);
    }

    function apply(p) {
        if (!live)
            return;
        if (switcher.running) {
            _again = true;
            return;
        }
        error = "";
        switcher.command = ["python3", Quickshell.shellDir + "/scripts/keyprofile.py", "apply", p || want];
        switcher.running = true;
    }
    property bool _again: false
    // a quick back-and-forth of the theme settles on the last one; at start Config.ready turns
    // true a moment before the file's values are in
    Timer {
        id: settle
        interval: 150
        onTriggered: root.sync()
    }
    onWantChanged: if (live)
        settle.restart()
    onLiveChanged: if (live)
        startSettle.restart()
    Timer {
        id: startSettle
        interval: 1000
        onTriggered: root.sync()
    }
    Connections {
        target: Niri
        function onDesktop10ProbedChanged() {
            if (root.live && root.want === "desktop10")
                settle.restart();
        }
    }

    Process {
        id: switcher
        stdout: StdioCollector {
            id: out
        }
        onExited: code => {
            const skin = root.pendingSkin;
            root.pendingSkin = "";
            try {
                const r = JSON.parse(out.text);
                root.profile = r.profile || "";
                if (r.error) {
                    root.refuse(r.error);
                    if (!skin && root.want === "desktop10")
                        root.restorePreviousSkin();
                } else {
                    if (skin) {
                        if (skin === "desktop10" && Config.settingsUi.skin !== skin)
                            Config.settingsUi.desktop10PreviousSkin = Config.settingsUi.skin;
                        Config.settingsUi.skin = skin;
                        Config.settingsUi.skinChosen = true;
                    }
                    if (r.changed)
                        Keybinds.refresh();
                }
            } catch (e) {
                root.refuse(String(e));
                if (!skin && root.want === "desktop10")
                    root.restorePreviousSkin();
            }
            if (root._again) {
                root._again = false;
                root.sync();
            }
        }
    }
}
