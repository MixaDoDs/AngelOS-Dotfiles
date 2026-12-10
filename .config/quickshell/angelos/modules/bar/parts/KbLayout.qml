import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.widgets

PxButton {
    id: root
    // screen readers (widgets/A11y.js): what this icon is
    Accessible.name: I18n.t("Раскладка клавиатуры", "Keyboard layout")
    Accessible.description: CapsLock.on ? Niri.layoutShort + ", Caps Lock" : Niri.layoutShort

    // Caps Lock on: the key's arrow next to the layout, the button lit (with one layout it shows up for that alone)
    visible: Niri.keyboardLayouts.length > 1 || CapsLock.on
    compact: true
    flat: true
    icon: CapsLock.on ? "caps" : ""
    checked: CapsLock.on
    // Desktop 10: Windows 10's three letters, in the interface's language ("ENG", "РУС")
    readonly property var winNames: I18n.english ? ({"EN": "ENG", "RU": "RUS", "UA": "UKR", "DE": "DEU", "FR": "FRA", "JP": "JPN", "BY": "BEL", "KZ": "KAZ"})
        : ({"EN": "ENG", "RU": "РУС", "UA": "УКР", "DE": "DEU", "FR": "FRA", "JP": "JPN", "BY": "БЕЛ", "KZ": "ҚАЗ"})
    text: Theme.desktop10 ? (winNames[Niri.layoutShort] || Niri.layoutShort) : Niri.layoutShort
    onClicked: {
        if (!Theme.desktop10 || Niri.keyboardLayouts.length < 2)
            return Niri.switchLayout(true);
        const point = root.mapToItem(null, 0, 0);
        menu.popup(Niri.keyboardLayouts.map((name, index) => ({
            "label": name,
            "checkable": true,
            "checked": index === Niri.currentLayout,
            "run": () => Niri.action("SwitchLayout", { "layout": { "Index": index } })
        })), "", point.x + root.width, point.y);
    }

    PxMenu {
        id: menu
        kind: "panel"
        panelId: "keyboard-layout"
        parentWindow: root.QsWindow.window
        anchor.edges: Edges.Top | Edges.Left
        anchor.gravity: Edges.Top | Edges.Left
    }
}
