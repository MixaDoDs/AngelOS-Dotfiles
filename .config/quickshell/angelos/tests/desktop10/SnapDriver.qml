import QtQuick
import Quickshell
import qs.config
import qs.modules
import qs.services

ShellRoot {
    property int step: 0

    Ipc {
        id: ipc
    }

    function expect(ok, name) {
        console.log("TEST " + name + (ok ? " PASS" : " FAIL"));
    }

    Timer {
        running: true
        repeat: true
        interval: 100
        onTriggered: {
            switch (step) {
            case 0:
                if (!Config.ready)
                    return;
                const rejected = ipc.settingsSkin("desktop10");
                expect(rejected === KeyProfile.error && !!rejected && !Theme.desktop10 && Config.settingsUi.skin === "classic",
                    "desktop10-unsupported-preserves-skin");
                Niri.desktop10Supported = true;
                Niri.desktop10Probed = true;
                expect(GoldenGate.setSkin("desktop10") === "pending" && !Theme.desktop10, "desktop10-waits-for-profile");
                step++;
                return;
            case 1:
                if (KeyProfile.busy)
                    return;
                expect(Theme.desktop10 && KeyProfile.profile === "desktop10", "desktop10-commits-with-profile");
                expect(SnapAssist.layoutsFor(null).length === 2, "desktop10-snap-halves-and-quarters");
                checkSnap();
                expect(ipc.settingsSkin("classic") === "pending" && Theme.desktop10, "desktop10-return-waits-for-profile");
                step++;
                return;
            default:
                if (KeyProfile.busy)
                    return;
                expect(!Theme.desktop10 && KeyProfile.profile === "pixel", "desktop10-returns-to-pixel-with-profile");
                Config.settingsUi.skin = "win10";
                Config.bar.startStyle = "classic";
                ipc.startText("files");
                expect(StartPrefs.current === "tiles" && !Shell.launcherOpen && Shell.startPrefill === "files",
                    "win10-ipc-search-uses-active-start");
                Qt.quit();
            }
        }
    }

    function checkSnap() {
        Niri.ready = true;
        Niri._setWorkspaces([
            { id: 1, output: "Test-1", idx: 1, is_active: true },
            { id: 2, output: "Test-1", idx: 2, is_active: false }
        ]);
        Niri._publishWindows([
            { id: 11, workspace_id: 1, is_floating: true },
            { id: 12, workspace_id: 1, is_floating: true },
            { id: 13, workspace_id: 1, is_floating: true },
            { id: 14, workspace_id: 2, is_floating: true }
        ]);
        Niri.windowSnapped(11, "Test-1", "left", [0, 0, 1000, 700]);
        expect(SnapAssist.offer && SnapAssist.offer.zone === "right" && SnapAssist.offer.wins.length === 2, "snap-initial-offer");
        Niri._handle('{"WindowClosed":{"id":12}}');
        expect(SnapAssist.offer && SnapAssist.offer.wins.length === 1 && SnapAssist.offer.wins[0].id === 13, "snap-refresh-after-candidate-closes");
        Niri._handle('{"WindowClosed":{"id":13}}');
        expect(SnapAssist.offer === null, "snap-dismiss-after-last-candidate-closes");
    }
}
