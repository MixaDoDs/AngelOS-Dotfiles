import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets
import qs.modules.bar

Item {
    id: root

    required property string screenName
    property bool above: true
    property bool showDate: true
    // in an upright bar (BarItem): as narrow as the bar. The hours and minutes alone in the big
    // line, the seconds and AM/PM small under them — "5:58 PM" (the 12-hour clock English
    // gets) and "17:58:23" in the title font stuck out of the bar and pushed its column aside
    property bool narrow: false
    readonly property var narrowParts: {
        const t = I18n.time(clock.date, false).split(" ");
        return [t[0], ((Config.bar.showSeconds ? Qt.formatTime(clock.date, ":ss") : "") + (t[1] ? " " + t[1] : "")).trim()];
    }
    readonly property var timeParts: {
        const t = I18n.time(clock.date, Config.bar.showSeconds).split(" ");
        return [t[0], t.slice(1).join(" ")];
    }
    // the hell bar (BarItem): the circle's text colours; the calendar open is its state
    property bool barInk: false
    readonly property bool barOpen: pop.visible
    activeFocusOnTab: Theme.desktop10
    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Календарь", "Calendar")
    Accessible.focusable: true
    Accessible.onPressAction: pop.toggle()
    Keys.onPressed: event => {
        if (Theme.desktop10 && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
            pop.toggle();
            event.accepted = true;
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: Theme.desktop10 && (mouse.containsMouse || root.barOpen || root.activeFocus)
        color: Theme.mix(Theme.face, root.barOpen ? Theme.accent : Theme.text, root.barOpen ? 0.26 : 0.10)
        border.width: root.activeFocus ? 1 : 0
        border.color: Theme.accent
    }

    implicitWidth: (d10.visible ? d10.implicitWidth : col.implicitWidth) + (Theme.desktop10 ? Theme.fit(6) : Theme.u * (barInk ? 8 : 10))
    implicitHeight: d10.visible ? d10.implicitHeight : col.implicitHeight

    // stands still under a fullscreen game or the lock screen
    SystemClock {
        id: clock
        enabled: !Shell.hiddenScreen(root.screenName)
        precision: Config.bar.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    // Desktop 10: Windows 10's two even lines, the time over the date ("9:02" / "08.12.2026"),
    // the seconds and the date as Settings → Personalization → Taskbar sets them
    Column {
        id: d10
        visible: Theme.desktop10 && !root.narrow
        anchors.centerIn: parent
        spacing: 0
        PxText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.time(clock.date, Config.bar.showSeconds)
            font.pixelSize: Math.max(Theme.sizeTiny, 12)
            color: Theme.text
        }
        PxText {
            visible: Config.desktop10Appearance.clockDate
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(clock.date, I18n.english ? "M/d/yyyy" : "dd.MM.yyyy")
            font.pixelSize: Math.max(Theme.sizeTiny, 12)
            color: Theme.text
        }
    }
    Column {
        id: col
        visible: !d10.visible
        anchors.centerIn: parent
        // the time; AM/PM (the 12-hour clock) small beside it, at the top like an index, so the
        // digits keep the line to themselves (the font's digits are all one width: the seconds
        // don't shake the bar)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.u
            PxText {
                id: hours
                // the hell bar keeps its one line
                text: root.narrow ? root.narrowParts[0] : root.barInk ? I18n.time(clock.date, Config.bar.showSeconds) : root.timeParts[0]
                kind: root.showDate ? "body" : "title"
                color: root.barInk ? (root.barOpen ? Theme.hellAccent : Theme.hellText) : Theme.text
            }
            PxText {
                visible: !root.narrow && !root.barInk && text !== ""
                y: Theme.u
                text: root.narrow ? "" : root.timeParts[1]
                kind: "tiny"
                color: root.barInk ? Theme.hellTextDim : Theme.textDim
            }
        }
        PxText {
            visible: root.narrow && text !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.narrow ? root.narrowParts[1] : ""
            kind: "tiny"
            dim: true
            color: root.barInk ? Theme.hellTextDim : Theme.textDim
        }
        PxText {
            visible: root.showDate
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.locale.toString(clock.date, Theme.desktop10 ? Locale.ShortFormat : I18n.english ? "ddd, MMM d" : "ddd d MMM")
            kind: "tiny"
            dim: true
            color: root.barInk ? Theme.hellTextDim : Theme.textDim
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pop.toggle()
    }

    // built when the pointer comes to the clock, gone a while after it closed (LazyPopup)
    LazyPopup {
        id: pop
        panelId: "calendar"
        anchorItem: root
        warm: mouse.containsMouse
        CalendarPanel {
            id: panel
            anchorItem: root
            above: root.above
        }
    }
}
