import QtQuick
import qs.config
import qs.services
import qs.widgets

// The thin strip at the bar's end, as in Windows: every window of the desktop in front on this
// screen goes; a click again brings them back (services/DeskMenu.showDesktop, Mod+D too).
Item {
    id: root
    property string screenName: ""
    property bool vertical: false

    activeFocusOnTab: Theme.desktop10
    Accessible.focusable: true
    Accessible.onPressAction: DeskMenu.showDesktop(root.screenName)
    Keys.onPressed: event => {
        if (Theme.desktop10 && [Qt.Key_Space, Qt.Key_Enter, Qt.Key_Return].includes(event.key)) {
            DeskMenu.showDesktop(screenName);
            event.accepted = true;
        }
    }
    Accessible.role: Accessible.Button
    Accessible.name: I18n.t("Показать рабочий стол", "Show the desktop")

    implicitWidth: vertical ? Theme.u * 14 : Theme.desktop10 ? Math.max(12, Theme.u * 5) : Theme.u * 3
    implicitHeight: vertical ? Theme.u * 3 : Theme.u * 14

    Rectangle {
        anchors.fill: parent
        anchors.margins: Theme.desktop10 ? 0 : Theme.u
        color: Theme.accent
        opacity: area.containsMouse || root.activeFocus ? 0.6 : Theme.desktop10 ? 0.1 : 0.18
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: DeskMenu.showDesktop(root.screenName)
    }
}
