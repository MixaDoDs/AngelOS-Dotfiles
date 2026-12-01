// The mini island (services/Island): a small browser of its own, a profile of its own
// (logins stay), no address bar. Its own process (qml6 + QtWebEngine): the shell can't host
// Chromium, and a page that falls over takes only this window with it.
// The shell talks by a little command file (ANGELOS_ISLAND_CMD, read here), the island
// answers with "ISLAND {json}" lines on stderr: fullscreen, browser {url} (↗: the shell opens
// it), helium {url} (the page into the user's Helium, the site remembered), closed.
// Commands: open {url}, browser (= ↗), quit. The window's own buttons (pin, see-through, full
// screen, away, close) are the shell's, in its ear above the window (modules/island/IslandEar):
// here only the page's — back, reload, its title (a handle to drag the window by), Helium.
import QtQuick
import QtQuick.Window
import QtWebEngine

Window {
    id: win
    // qml6 Island.qml -- URL CMDFILE WIDTH HEIGHT [dev] [shell-opens] [helium]   (the size: services/Island.startSize)
    // shell-opens: the shell opens ↗'s page (a shell of before it: the island does)
    // helium: the user has Helium — the button that moves the page there (with their logins)
    readonly property var args: {
        const a = Qt.application.arguments;
        return a.slice(a.indexOf("--") + 1);
    }
    width: Number(args[2] || 960)
    height: Number(args[3] || 640)
    visible: true
    color: "#16141c"
    // the niri rule finds it by this title (the page's own title goes into the strip)
    title: args.indexOf("dev", 4) > 0 ? "angelOS · Остров [dev]" : "angelOS · Остров"
    readonly property bool shellOpens: args.indexOf("shell-opens", 4) > 0
    readonly property bool helium: args.indexOf("helium", 4) > 0

    readonly property string cmdFile: args[1] || ""
    property int seq: -1

    // our Lens page (services/Island.lens) is a file that posts the picture to Google: only it
    // may reach the net from file:// (a page loaded from a file can't otherwise)
    property string origin: ""          // what it was last asked to open
    function go(u) {
        origin = u;
        view.settings.localContentCanAccessRemoteUrls = /^file:\/\/.*\/angelos-island-lens\.html$/.test(u);
        view.url = u;
    }
    // Google's "unusual traffic" check (/sorry/, a captcha: a profile Google doesn't know gets it,
    // through a VPN all the more): the same request goes to the default browser, where the user
    // is known (20.10). Our Lens page goes whole (its picture is in it); a link by its own address.
    function sorry(u) {
        const m = /[?&]continue=([^&]+)/.exec(u);
        const back = m ? decodeURIComponent(m[1]) : "";
        toBrowser(/angelos-island-lens\.html$/.test(origin) || !/^https?:/.test(back) ? origin : back);
    }
    // ↗: the page it is on now (not the link it opened with) goes to the default browser —
    // the shell opens it (xdg-open, as all its links); on its own, the island opens it itself
    function toBrowser(target) {
        const u = target || view.url.toString();
        if (win.shellOpens)
            win.say({
                "ev": "browser",
                "url": u
            });
        else
            Qt.openUrlExternally(u);
        win.say({
            "ev": "closed"
        });
        Qt.quit();
    }
    function say(o) {
        console.warn("ISLAND " + JSON.stringify(o));
    }
    // the page into the user's Helium: there with their logins; the shell keeps the site for it
    function toHelium() {
        win.say({
            "ev": "helium",
            "url": view.url.toString()
        });
        win.say({
            "ev": "closed"
        });
        Qt.quit();
    }

    // shortcut: polls the command file (qml6 has no stdin), cheap at 4 Hz; a socket if it ever matters
    Timer {
        interval: 250
        running: win.cmdFile !== ""
        repeat: true
        onTriggered: {
            const x = new XMLHttpRequest();
            x.open("GET", "file://" + win.cmdFile, false);
            try {
                x.send();
            } catch (e) {
                return;
            }
            let c;
            try {
                c = JSON.parse(x.responseText);
            } catch (e) {
                return;
            }
            if (!c || typeof c.seq !== "number" || c.seq === win.seq)
                return;
            const first = win.seq < 0;
            win.seq = c.seq;
            if (first && c.cmd === "open" && c.url === win.args[0])
                return; // the link on the command line (a newer one, sent while it started, goes)
            if (c.cmd === "open")
                win.go(c.url);
            else if (c.cmd === "browser")
                win.toBrowser();
            else if (c.cmd === "quit")
                Qt.quit();
        }
    }

    WebEngineProfilePrototype {
        id: proto
        storageName: "angelos-island"
        persistentCookiesPolicy: WebEngineProfile.AllowPersistentCookies
    }

    WebEngineView {
        id: view
        anchors.fill: parent
        anchors.topMargin: strip.height
        // the profile once the prototype is complete: bound in place, instance() ran before
        // storageName was set and handed out an off-the-record profile (no login was ever kept)
        Component.onCompleted: {
            view.profile = proto.instance();
            win.go(win.args[0] || "about:blank");
        }
        // a link that wants a new window stays here
        onNewWindowRequested: r => view.url = r.requestedUrl
        onUrlChanged: if (/^https:\/\/(www\.|ipv4\.|ipv6\.)?google\.[a-z.]+\/sorry\//.test(url.toString()))
            win.sorry(url.toString())
        onFullScreenRequested: r => {
            r.accept();
            win.say({
                "ev": "fullscreen",
                "on": r.toggleOn
            });
        }
    }

    // the strip: the page's own buttons; the rest of it is a handle to move the window by
    Rectangle {
        id: strip
        width: parent.width
        height: view.isFullScreen ? 0 : 34       // a video full screen: the page alone
        visible: height > 0
        color: "#16141c"
        DragHandler {
            target: null
            onActiveChanged: if (active)
                win.startSystemMove()
        }
        TapHandler {
            onDoubleTapped: win.say({
                    "ev": "fullscreen"
                })
        }
        Row {
            id: left
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Btn {
                glyph: "‹"
                tip: "Назад"
                enabled: view.canGoBack
                onHit: view.goBack()
            }
            Btn {
                glyph: view.loading ? "×" : "↻"
                tip: view.loading ? "Стоп" : "Обновить"
                onHit: view.loading ? view.stop() : view.reload()
            }
        }
        Text {
            anchors.left: left.right
            anchors.right: right.left
            anchors.margins: 6
            anchors.verticalCenter: parent.verticalCenter
            text: view.title || view.url
            elide: Text.ElideRight
            color: "#d8d0ea"
            font.pixelSize: 12
        }
        Row {
            id: right
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            // with Helium: the page there, logged in (its site goes there from now on);
            // without: the default browser
            Btn {
                visible: win.helium && /^https?:/.test(view.url.toString())
                glyph: "Войти через Helium"
                tip: "Открыть здесь же в Helium — с вашими входами. Сайт запомнится."
                onHit: win.toHelium()
            }
            Btn {
                visible: !win.helium
                glyph: "↗"
                tip: "Открыть в браузере"
                onHit: win.toBrowser()
            }
        }
    }

    // the tip of the button under the pointer, under the strip
    Rectangle {
        visible: tipText.text !== ""
        x: Math.max(4, Math.min(win.width - width - 4, win.tipX - width / 2))
        y: strip.height + 4
        width: tipText.implicitWidth + 14
        height: tipText.implicitHeight + 8
        radius: 6
        color: "#ee26222f"
        Text {
            id: tipText
            anchors.centerIn: parent
            text: win.tip
            color: "#e8e0ff"
            font.pixelSize: 12
        }
    }
    property string tip: ""
    property real tipX: 0

    component Btn: Rectangle {
        id: b
        property string glyph
        property string tip
        signal hit
        width: Math.max(26, label.implicitWidth + 14)
        height: 26
        radius: 7
        color: ma.containsMouse && enabled ? "#33c9b8ff" : "transparent"
        opacity: enabled ? 1 : 0.35
        Text {
            id: label
            anchors.centerIn: parent
            text: b.glyph
            color: "#e8e0ff"
            font.pixelSize: b.glyph.length > 2 ? 12 : 15
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: {
                if (containsMouse) {
                    win.tip = b.tip;
                    win.tipX = b.mapToItem(null, b.width / 2, 0).x;
                } else if (win.tip === b.tip) {
                    win.tip = "";
                }
            }
            onClicked: if (b.enabled)
                b.hit()
        }
    }
}
