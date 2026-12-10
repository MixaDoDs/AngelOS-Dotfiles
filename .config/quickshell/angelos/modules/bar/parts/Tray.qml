pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.config
import qs.services
import qs.widgets
import qs.modules.bar

PxButton {
    id: root

    // screen readers (widgets/A11y.js): what this icon is
    Accessible.name: I18n.t("Значки в трее", "Tray icons")

    property bool above: true
    // a taskbar on the left or the right edge (BarItem): the popup opens sideways, the arrow too
    property bool vertical: false
    // Settings → Bar → Icons → Tray density: columns, cell, icon and gap in art pixels
    readonly property var densities: ({
            "compact": [6, 13, 9, 2],
            "normal": [5, 17, 11, 3],
            "airy": [4, 20, 12, 5],
            "spacious": [3, 24, 14, 7]
        })
    readonly property var density: densities[Config.bar.trayDensity] || densities.normal
    // Desktop 10: Windows 10's overflow — 40 px cells with 16–20 px icons, as square a block as
    // the icons make (up to five across), no gaps
    readonly property int cellSize: Theme.desktop10 ? Math.max(40, Theme.fit(20)) : Theme.u * density[1]
    readonly property int iconSize: Theme.desktop10 ? Math.max(18, Theme.fit(9)) : Theme.u * density[2]
    readonly property int cellGap: Theme.desktop10 ? 0 : Theme.u * density[3]
    readonly property int columns: Theme.desktop10 ? Math.max(1, Math.min(5, Math.ceil(Math.sqrt(loose.length)))) : density[0]
    // the ones pinned to the bar (BarLayout "tray:<id>"; Desktop 10: the ones chosen for the
    // taskbar, Desktop10Tray) stand there, not here
    readonly property var loose: Theme.desktop10 ? Desktop10Tray.hidden : SystemTray.items.values.filter(t => !BarLayout.pinned(t))
    readonly property int rows: Math.ceil(loose.length / columns)
    readonly property real gridHeight: Math.max(0, rows * (cellSize + cellGap) - cellGap)
    compact: true
    flat: true
    icon: vertical ? ((BarLayout.side === "left") !== pop.visible ? "arrowRight" : "arrowLeft") : pop.visible === root.above ? "arrowDown" : "arrowUp"
    checked: pop.visible
    onClicked: pop.toggle()

    // built when the pointer comes to the button, gone a while after it closed (LazyPopup)
    LazyPopup {
        id: pop
        panelId: "tray"
        anchorItem: root
        warm: root.hovered
        BarPopup {
            id: popup
            panelId: "tray"
            flatChrome: Theme.desktop10
            anchorItem: root
            above: root.above
            title: I18n.t("Системный трей", "System tray")
            icon: "layers"
            contentWidth: Theme.desktop10 ? root.columns * root.cellSize : Math.max(Theme.u * 80, root.columns * (root.cellSize + root.cellGap) - root.cellGap + Theme.u * 19)
            contentHeight: Theme.desktop10 ? Math.max(root.cellSize, root.gridHeight) : Math.min(Theme.u * 130, Math.max(Theme.u * 26, root.gridHeight + Theme.u * 4))
            Flickable {
                id: viewport
                anchors.fill: parent
                contentWidth: width
                clip: true
                // (Desktop 10: the icons drag out of it; it scrolls only when they don't fit)
                interactive: !Theme.desktop10 || contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                contentHeight: root.gridHeight + (Theme.desktop10 ? 0 : Theme.u * 2)
                Grid {
                    id: grid
                    width: parent.width
                    columns: root.columns
                    spacing: root.cellGap
                    Repeater {
                        model: root.loose
                        PxButton {
                            id: cell
                            required property var modelData
                            width: root.cellSize
                            height: width
                            flat: true
                            TintedImage {
                                anchors.centerIn: parent
                                size: root.iconSize
                                // a name the icon theme lacks: ours, not the checkerboard
                                source: StdIcon.safe(cell.modelData.icon, "application-x-executable")
                                fallback: StdIcon.safe("", "application-x-executable")
                                mode: Theme.desktop10 || cell.hovered ? "off" : Config.bar.trayTint
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: m => {
                                    if (m.button === Qt.MiddleButton)
                                        cell.modelData.secondaryActivate();
                                    else if (m.button === Qt.RightButton || cell.modelData.onlyMenu) {
                                        menu.handle = cell.modelData.hasMenu ? cell.modelData.menu : null;
                                        menu.tray = cell.modelData;
                                        menu.toggle();
                                    } else {
                                        cell.modelData.activate();
                                        popup.visible = false;
                                    }
                                }
                                onWheel: w => cell.modelData.scroll(w.angleDelta.y, false)
                            }
                            // Desktop 10: dragged out of «^», it stands on the taskbar (Windows 10's)
                            transform: Translate {
                                x: cellDrag.active ? cellDrag.activeTranslation.x : 0
                                y: cellDrag.active ? cellDrag.activeTranslation.y : 0
                            }
                            z: cellDrag.active ? 10 : 0
                            DragHandler {
                                id: cellDrag
                                enabled: Theme.desktop10
                                target: null
                                onActiveChanged: if (!active && (Math.abs(activeTranslation.y) > root.cellSize * 0.8 || Math.abs(activeTranslation.x) > root.cellSize * 0.8)) {
                                    Desktop10Tray.setOnTaskbar(cell.modelData, true);
                                    if (!Desktop10Tray.hidden.length)
                                        popup.visible = false;
                                }
                            }
                        }
                    }
                }
            }
            PxText {
                anchors.centerIn: parent
                visible: root.loose.length === 0
                text: I18n.t("Трей пуст", "No tray apps")
                dim: true
            }
        }
    }
    // Anchor menus to the bar button, which stays alive when overflow closes.
    TrayMenu {
        id: menu
        anchorItem: root
        above: root.above
    }
}
