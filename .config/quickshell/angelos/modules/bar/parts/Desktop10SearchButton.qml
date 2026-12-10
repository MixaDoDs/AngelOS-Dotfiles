import QtQuick
import qs.config
import qs.services
import qs.widgets

// Desktop 10's search on the taskbar, as Windows 10's (Settings → Personalization → Taskbar →
// Search): the box «Type here to search» or the magnifier alone; either opens the search flyout
// (modules/bar/Desktop10Search), which types in this box when it is one. A narrow or upright
// taskbar keeps the magnifier.
Item {
    id: root

    property string screenName: ""
    property var barWindow: null
    property bool vertical: false
    readonly property bool box: Config.desktop10Appearance.search === "box" && !vertical && !!barWindow && barWindow.width >= 700
    readonly property bool open: Shell.searchScreen !== "" && Shell.searchScreen === screenName

    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Поиск", "Search")
    Accessible.onPressAction: Shell.toggleSearch(screenName)
    activeFocusOnTab: true
    Keys.onPressed: e => {
        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key)) {
            Shell.toggleSearch(root.screenName);
            e.accepted = true;
        }
    }

    implicitWidth: box ? Math.round(Math.min(344, Math.max(220, barWindow.width * 0.27))) : barWindow && barWindow.barHeight ? barWindow.barHeight : icon.implicitWidth
    implicitHeight: box ? 40 : icon.implicitHeight

    // the box: a lighter field the height of the taskbar
    Rectangle {
        visible: root.box
        anchors.fill: parent
        color: Theme.dark ? (mouse.containsMouse ? "#4a4a4a" : "#3c3c3c") : (mouse.containsMouse ? "#ffffff" : "#f5f5f5")
        border.width: Theme.dark ? 0 : 1
        border.color: "#c4c4c4"
        PxIcon {
            id: lens
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            pixel: 2
            ink: Theme.text
        }
        PxText {
            x: lens.x + lens.width + 10
            width: parent.width - x - 10
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: I18n.t("Введите здесь текст для поиска", "Type here to search")
            font.pixelSize: 13
            color: Theme.textDim
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: Shell.toggleSearch(root.screenName)
        }
    }
    PxButton {
        id: icon
        visible: !root.box
        anchors.fill: parent
        icon: "search"
        flatChrome: true
        compact: true
        checked: root.open
        Accessible.name: I18n.t("Поиск", "Search")
        onClicked: Shell.toggleSearch(root.screenName)
    }

    // the flyout opens from here
    Component.onCompleted: if (screenName && barWindow)
        Shell.registerSearchButton(screenName, root, barWindow)
    Component.onDestruction: Shell.unregisterSearchButton(screenName, root)
}
