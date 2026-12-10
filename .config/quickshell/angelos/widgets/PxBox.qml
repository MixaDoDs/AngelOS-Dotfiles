import QtQuick
import QtQuick.Shapes
import qs.config

// Win98-style bevelled box. raised by default, `sunken` for inputs/pressed.
// By day (Theme.zine) it is flat: the outline alone, no bevels.
// `hell: Theme.hell` gives it hell's obsidian bevels (Theme.realm).
Item {
    id: root

    property bool hell: false
    readonly property string settingsSkin: hell ? "classic" : Theme.settingsSkinFor(root.parent)
    // the P5 settings window: a flat paper plate with a black outline
    readonly property bool p5: settingsSkin === "p5"
    property color color: hell ? Theme.hellFace : p5 ? Theme.p5Paper2 : Theme.face
    property int bevel: Theme.desktop10 ? 1 : settingsSkin === "windose" ? Math.max(1, Math.floor(Theme.u / 2)) : Theme.u
    property bool sunken: false
    property bool outline: true
    property int cornerStep: 0           // optional two-step pixel corners
    // (Desktop 10: Windows 10's one flat pixel of outline, no bevel)
    property bool flat: settingsSkin === "windose" || p5 || (Theme.zine && !hell) || Theme.desktop10
    property bool shadow: false
    property int shadowSize: Theme.u * 2
    property color shadowColor: Qt.alpha(Theme.shadow, Theme.shadowAlpha)
    property color hiColor: hell ? Theme.hellHi : settingsSkin === "windose" ? Theme.windoseLine : Theme.hi
    property color loColor: hell ? Theme.hellLo : settingsSkin === "windose" ? Theme.windoseLine : Theme.lo
    property color edgeColor: hell ? Theme.hellEdge : settingsSkin === "windose" ? Theme.windoseLine : p5 ? Theme.p5Black : Theme.edge
    readonly property int ob: outline ? bevel : 0
    readonly property int inset: ob + (flat ? 0 : bevel)
    default property alias content: inner.data

    // hard pixel shadow (right + bottom strips so translucent boxes stay clean)
    Rectangle {
        visible: root.shadow
        x: root.width
        y: root.shadowSize
        width: root.shadowSize
        height: root.height
        color: root.shadowColor
    }
    Rectangle {
        visible: root.shadow
        x: root.shadowSize
        y: root.height
        width: root.width
        height: root.shadowSize
        color: root.shadowColor
    }

    Rectangle {
        visible: root.cornerStep === 0
        anchors.fill: parent
        color: root.color
        border.width: root.ob
        border.color: root.edgeColor
    }
    Loader {
        active: root.cornerStep > 0
        anchors.fill: parent
        sourceComponent: Shape {
            ShapePath {
                fillColor: root.color
                strokeColor: root.edgeColor
                strokeWidth: root.ob || -1
                joinStyle: ShapePath.MiterJoin

                PathPolyline {
                    path: {
                        const step = root.cornerStep;
                        const edge = root.ob / 2;
                        const w = root.width - 2 * edge;
                        const h = root.height - 2 * edge;
                        // Upper-left, then mirror it around the other three corners.
                        const corner = [[0, 2], [1, 2], [1, 1], [2, 1], [2, 0]];
                        const reverse = corner.slice().reverse();
                        const points = corner.map(([x, y]) => Qt.point(edge + x * step, edge + y * step));
                        return points.concat(
                            reverse.map(([x, y]) => Qt.point(edge + w - x * step, edge + y * step)),
                            corner.map(([x, y]) => Qt.point(edge + w - x * step, edge + h - y * step)),
                            reverse.map(([x, y]) => Qt.point(edge + x * step, edge + h - y * step)),
                            points[0]);
                    }
                }
            }
        }
    }
    Rectangle {
        visible: !root.flat
        x: root.ob + root.cornerStep
        y: root.ob
        width: root.width - 2 * x
        height: root.bevel
        color: root.sunken ? root.loColor : root.hiColor
    }
    Rectangle {
        visible: !root.flat
        x: root.ob
        y: root.ob + root.cornerStep
        width: root.bevel
        height: root.height - 2 * y
        color: root.sunken ? root.loColor : root.hiColor
    }
    Rectangle {
        visible: !root.flat
        x: root.ob + Math.max(root.bevel, root.cornerStep)
        y: root.height - root.ob - root.bevel
        width: root.width - x - root.ob - root.cornerStep
        height: root.bevel
        color: root.sunken ? root.hiColor : root.loColor
    }
    Rectangle {
        visible: !root.flat
        x: root.width - root.ob - root.bevel
        y: root.ob + Math.max(root.bevel, root.cornerStep)
        width: root.bevel
        height: root.height - y - root.ob - root.cornerStep
        color: root.sunken ? root.hiColor : root.loColor
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: root.inset
    }
}
