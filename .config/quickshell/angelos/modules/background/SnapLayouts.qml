pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services

// The green button's Snap Layouts (DesktopMenu.openGreen, services/SnapAssist), as in Windows
// 11: the screen's layouts as little screens split into their parts; the part under the pointer
// lights up, a click snaps the window there and the rest of the layout is offered to the desk's
// other windows. Three to a row, as tall as the screen is to its width.
Item {
    id: root

    property var win: null
    property var screen: null
    property var t: ({})                    // the menu's colours (MenuLook.tokens)
    signal picked

    readonly property int u: Theme.u
    // Desktop 10: Windows 11's look — rounded parts with a gap between, plain pixels, not art ones
    readonly property bool win11: Theme.desktop10
    readonly property int k: win11 ? 1 : u
    readonly property var layouts: SnapAssist.layoutsFor(screen)
    readonly property real aspect: screen && screen.width > 0 ? screen.height / screen.width : 9 / 16
    readonly property int miniW: win11 ? (aspect > 1 ? 40 : 76) : (aspect > 1 ? 16 : 30) * u
    readonly property int miniH: Math.round(miniW * aspect / k) * k
    property int perRow: Math.min(3, layouts.length)
    // a point over the layouts that lights the part under it as the pointer would (the snap
    // bar: the pointer is the compositor's while it drags a window), in this item's coordinates
    property point at: Qt.point(-1, -1)
    readonly property var atPart: partAt(at.x, at.y)
    // the layout and the part at x, y: [index, zone], or null
    function partAt(x, y) {
        for (let i = 0; i < layouts.length; i++) {
            const mx = flow.leftPadding + (i % perRow) * (miniW + flow.spacing);
            const my = flow.topPadding + Math.floor(i / perRow) * (miniH + flow.spacing);
            for (const z of layouts[i]) {
                const f = SnapAssist.zones[z];
                if (x >= mx + f[0] * miniW && x < mx + (f[0] + f[2]) * miniW && y >= my + f[1] * miniH && y < my + (f[1] + f[3]) * miniH)
                    return [i, z];
            }
        }
        return null;
    }

    implicitWidth: perRow * miniW + (perRow - 1) * flow.spacing + flow.leftPadding + flow.rightPadding
    implicitHeight: flow.implicitHeight
    width: parent ? parent.width : implicitWidth
    height: visible ? implicitHeight : 0

    Flow {
        id: flow
        width: parent.width
        leftPadding: root.win11 ? 10 : 4 * root.u
        rightPadding: root.win11 ? 10 : 4 * root.u
        topPadding: root.win11 ? 10 : 3 * root.u
        bottomPadding: root.win11 ? 10 : 3 * root.u
        spacing: root.win11 ? 10 : 3 * root.u

        Repeater {
            model: root.layouts
            // one layout: a little screen, its parts with a pixel of seam between them
            Rectangle {
                id: mini
                required property var modelData
                required property int index
                width: root.miniW
                height: root.miniH
                color: root.win11 ? "transparent" : root.t.edge || Theme.edge
                Repeater {
                    model: mini.modelData
                    Rectangle {
                        id: part
                        required property string modelData
                        readonly property var f: SnapAssist.zones[modelData]
                        // whole art pixels, a seam of one on each side (Windows 11: two plain pixels)
                        readonly property int x0: Math.round(f[0] * mini.width / root.k) * root.k
                        readonly property int x1: Math.round((f[0] + f[2]) * mini.width / root.k) * root.k
                        readonly property int y0: Math.round(f[1] * mini.height / root.k) * root.k
                        readonly property int y1: Math.round((f[1] + f[3]) * mini.height / root.k) * root.k
                        readonly property int seam: root.win11 ? 2 : root.u
                        x: x0 + seam
                        y: y0 + seam
                        width: x1 - x0 - 2 * seam
                        height: y1 - y0 - 2 * seam
                        readonly property bool lit: hover.containsMouse || (!!root.atPart && root.atPart[0] === mini.index && root.atPart[1] === modelData)
                        radius: root.win11 ? 4 : 0
                        border.width: root.win11 && !lit ? 1 : 0
                        border.color: Qt.alpha(Theme.text, 0.14)
                        color: root.win11 ? (lit ? Theme.desktop10Accent : Theme.dark ? "#3a3a3a" : "#e3e3e3") : lit ? (root.t.lit || Theme.select) : (root.t.tileBg || Theme.face)
                        Behavior on color {
                            enabled: root.win11
                            ColorAnimation {
                                duration: Motion.ms(90)
                            }
                        }
                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.win)
                                    SnapAssist.snap(root.win.id, part.modelData, mini.modelData, root.screen ? root.screen.name : "");
                                root.picked();
                            }
                        }
                    }
                }
            }
        }
    }
}
