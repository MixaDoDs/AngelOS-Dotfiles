pragma ComponentBehavior: Bound

import QtQuick
import "../../widgets" as Widgets

Widgets.ContextClick {
    id: root

    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    preventStealing: true
    required property color accent
    property int stroke: 1
    property bool animate: true
    property bool selectionEnabled: true
    property bool menuOpen: false
    property point origin
    property bool holding: false
    property bool active: false

    signal areaChanged(rect area)
    signal cleared()
    signal dismissMenu()

    function track(x, y) {
        x = Math.round(Math.max(0, Math.min(width, x)));
        y = Math.round(Math.max(0, Math.min(height, y)));
        const dx = Math.abs(x - origin.x);
        const dy = Math.abs(y - origin.y);
        if (!active && Math.max(dx, dy) < 5)
            return;
        const area = Qt.rect(Math.min(origin.x, x), Math.min(origin.y, y), Math.max(1, dx), Math.max(1, dy));
        outline.bounds = area;
        active = true;
        areaChanged(area);
    }

    function cancel() {
        if (active)
            cleared();
        holding = false;
        active = false;
    }
    onSelectionEnabledChanged: if (!selectionEnabled) cancel()
    onMenuOpenChanged: if (menuOpen) cancel()

    // The existing desktop MouseArea owns the press. Controls above it take
    // their own clicks. Passive or transparent items leave the press here.
    Connections {
        target: root
        function onPressed(mouse) {
            if (mouse.buttons !== Qt.LeftButton) {
                root.cancel();
            } else if (root.menuOpen) {
                // Wayland's popup grab can deliver coordinates relative to the menu.
                root.dismissMenu();
            } else if (root.selectionEnabled) {
                root.origin = Qt.point(Math.round(mouse.x), Math.round(mouse.y));
                root.holding = true;
            }
        }
        function onPositionChanged(mouse) {
            if (root.holding && mouse.buttons === Qt.LeftButton)
                root.track(mouse.x, mouse.y);
        }
        function onReleased(mouse) {
            if (!root.holding || mouse.button !== Qt.LeftButton)
                return;
            root.track(mouse.x, mouse.y);
            if (!root.active)
                root.cleared();
            root.holding = false;
            root.active = false;
        }
        function onCanceled() {
            root.cancel();
        }
    }

    Rectangle {
        id: outline
        property rect bounds
        x: bounds.x
        y: bounds.y
        width: bounds.width
        height: bounds.height
        visible: opacity > 0
        opacity: root.active ? 1 : 0
        color: Qt.alpha(root.accent, 0.13)
        border.width: root.stroke
        border.color: Qt.alpha(root.accent, 0.9)
        Behavior on opacity {
            enabled: root.animate && !root.active
            NumberAnimation { duration: 140; easing.type: Easing.OutQuad }
        }
    }
}
