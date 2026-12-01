import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// The mini island's ear (services/Island): the window's own buttons on a little tab over its top
// right corner, the same for our island and the Helium one — pinned (above every window, full
// screen ones too, on every desk), see-through (a click steps, the wheel goes finer), full screen,
// away (Mod+Alt+I brings it back), closed. The name of the button under the pointer stands to
// its left; held anywhere else, it moves the island (niri's own move, magnetic edges). Shown
// while the island has the focus or is dragged; not in full screen, away, on a desk not in front
// or in the overview.
Scope {
    LazyLoader {
        active: Island.running
        PanelWindow {
            id: ear
            readonly property var box: Island.box
            readonly property var ws: Island.win ? Niri.workspaceById(Island.win.workspace_id) : null
            property string hint: ""
            // in sight with the island (dragged too: it goes along); shown (and taking the
            // pointer) while it has the focus or is held
            readonly property bool shown: !!Island.win && (Niri.focusedWindowId === Island.win.id || hover.hovered || drag.active || Island.dragged)
            screen: Shell.screenByName(Island.output)
            visible: !!box && (ws ? ws.is_active : Island.dragged) && !Island.away && !Niri.overviewOpen
            mask: Region {
                item: ear.shown ? plate : null
            }
            anchors {
                top: true
                left: true
            }
            exclusionMode: ExclusionMode.Ignore
            // a size of its own, room for the longest hint: a window resized under the pointer
            // lagged behind its plate (the buttons cut off); the room left of the plate is see-through
            // and takes no pointer (the mask)
            readonly property int room: Theme.u * 170
            // over the top right corner; no room above (under the bars): inside, along the top
            readonly property int atLeft: box ? Math.max(0, Math.round(box[0] + box[2] - width - Theme.u * 6)) : 0
            readonly property int atTop: {
                if (!box)
                    return 0;
                const above = Math.round(box[1] - height + Theme.u);
                return above >= Island.area().t ? above : Math.round(box[1] + Theme.u * 2);
            }
            // a niri without MoveWindowWithPointer: the ear moves the island itself, held still
            // meanwhile (the pointer's place is reckoned from it)
            property var held: null
            margins.left: held ? held[0] : atLeft
            margins.top: held ? held[1] : atTop
            implicitWidth: room + buttons.implicitWidth + Theme.u * 5
            implicitHeight: plate.height
            color: "transparent"
            WlrLayershell.namespace: "angelos-island-ear"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            HoverHandler {
                id: hover
            }
            property var want: null
            Timer {
                id: step
                interval: 16
                onTriggered: if (ear.want) {
                    Island.move(ear.want[0], ear.want[1]);
                    ear.want = null;
                }
            }

            // the ear is a handle too (Helium's window has no title bar of its own in the
            // scrolling layout): held, niri moves the island with the pointer — its magnetic
            // edges and throws as for any window, the ear going along
            PxBox {
                id: plate
                anchors.right: parent.right
                MouseArea {
                    anchors.fill: parent
                    enabled: Niri.moveWithPointer
                    cursorShape: Qt.SizeAllCursor
                    onPressed: mouse => {
                        if (Island.win)
                            Niri.action("MoveWindowWithPointer", {
                                "id": Island.win.id
                            });
                        // niri takes the pointer from here: no press left hanging in the ear
                        mouse.accepted = false;
                    }
                }
                DragHandler {
                    id: drag
                    enabled: !Niri.moveWithPointer
                    target: null
                    property var from: null     // [island x, y, pointer x, y]
                    onActiveChanged: {
                        if (active && Island.box) {
                            ear.held = [ear.margins.left, ear.margins.top];
                            from = [Island.box[0], Island.box[1], ear.held[0] + plate.x + centroid.position.x, ear.held[1] + centroid.position.y];
                        } else {
                            from = null;
                            ear.held = null;
                        }
                    }
                    onCentroidChanged: if (active && from) {
                        ear.want = [Math.round(from[0] + ear.held[0] + plate.x + centroid.position.x - from[2]), Math.round(from[1] + ear.held[1] + centroid.position.y - from[3])];
                        if (!step.running)
                            step.start();
                    }
                }
                opacity: ear.shown ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.ms(120)
                    }
                }
                width: row.implicitWidth + Theme.u * 4
                height: row.implicitHeight + Theme.u * 4
                Row {
                    id: row
                    x: Theme.u * 2
                    y: Theme.u * 2
                    spacing: Theme.u
                    // the grip: six dots
                    Grid {
                        anchors.verticalCenter: parent.verticalCenter
                        columns: 2
                        spacing: Theme.u
                        leftPadding: Theme.u
                        rightPadding: Theme.u
                        Repeater {
                            model: 6
                            Rectangle {
                                width: Theme.u
                                height: Theme.u
                                color: Theme.text
                                opacity: drag.active || Island.dragged ? 1 : 0.55
                            }
                        }
                    }
                    PxText {
                        id: hintText
                        visible: ear.hint !== ""
                        width: visible ? Math.min(implicitWidth, ear.room - Theme.u * 4) : 0
                        elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: Theme.u * 2
                        leftPadding: Theme.u * 2
                        text: ear.hint
                        kind: "tiny"
                    }
                    Row {
                        id: buttons
                        spacing: Theme.u
                        EarButton {
                            host: ear
                            visible: Island.canPin
                            icon: "pin"
                            checkable: true
                            checked: Island.pinned
                            tip: Island.pinned ? I18n.t("Открепить", "Unpin") : I18n.t("Поверх всего и на всех столах", "On top of everything, on every desk")
                            onClicked: Island.setPinned(!Island.pinned)
                        }
                        EarButton {
                            host: ear
                            visible: Niri.windowOpacity
                            icon: "drop"
                            checked: Island.alpha < 1
                            tip: I18n.t("Прозрачность ", "See-through ") + Math.round((1 - Island.alpha) * 100) + I18n.t(" % · колесо — точнее", " % · the wheel: finer")
                            onClicked: Island.nextAlpha()
                            WheelHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                onWheel: e => {
                                    const dy = e.angleDelta.y || e.pixelDelta.y;
                                    if (dy)
                                        Island.setAlpha(Island.alpha + (dy > 0 ? 0.05 : -0.05));
                                }
                            }
                        }
                        EarButton {
                            host: ear
                            icon: "maximize"
                            tip: I18n.t("На весь экран", "Full screen")
                            onClicked: Island.fullscreen()
                        }
                        EarButton {
                            host: ear
                            icon: "minimize"
                            tip: I18n.t("Спрятать · вернуть: Win+Alt+I", "Put away · back: Win+Alt+I")
                            onClicked: Island.putAway()
                        }
                        EarButton {
                            host: ear
                            icon: "close"
                            tip: I18n.t("Закрыть", "Close")
                            onClicked: Island.close()
                        }
                    }
                }
            }
            RightClickGuard {}
        }
    }
}
