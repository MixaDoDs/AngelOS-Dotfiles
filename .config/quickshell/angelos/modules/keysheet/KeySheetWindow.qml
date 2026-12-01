pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// The shortcut sheet (services/KeySheet): over everything on the focused screen, the theme's
// niri keys in their sections as cards. Held Meta: a look that never takes the keyboard. Mod+/:
// it stays, takes the keyboard for its search, Esc or a click outside closes it.
Scope {
    LazyLoader {
        active: KeySheet.shown

        PanelWindow {
            id: win
            readonly property bool open: KeySheet.mode === "open"
            readonly property int u: Theme.u
            property string query: ""
            readonly property var groups: {
                const q = query.trim().toLowerCase();
                if (!q)
                    return KeySheet.groups;
                return KeySheet.groups.map(g => ({
                            "title": g.title,
                            "rows": g.rows.filter(r => (r.label + " " + r.keys + " " + g.title).toLowerCase().includes(q))
                        })).filter(g => g.rows.length);
            }

            screen: Shell.focusedScreen
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "angelos-keysheet"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            // a held look never takes the pointer either: the windows under it stay as they are
            mask: open ? null : emptyMask
            Region {
                id: emptyMask
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.alpha("#000000", 0.55)
                MouseArea {
                    anchors.fill: parent
                    enabled: win.open
                    onClicked: KeySheet.close()
                }
            }
            NumberAnimation {
                id: shownAnim
                running: true
                target: sheet
                property: "opacity"
                from: 0
                to: 1
                duration: Motion.calm ? 0 : 140
            }

            PxBox {
                id: sheet
                anchors.centerIn: parent
                width: Math.min(parent.width - win.u * 24, win.u * 420)
                height: Math.min(parent.height - win.u * 24, head.height + flick.contentHeight + win.u * 14)
                shadow: true

                // a click on the sheet itself is not a click outside
                MouseArea {
                    anchors.fill: parent
                }
                Item {
                    id: head
                    x: win.u * 5
                    y: win.u * 4
                    width: parent.width - win.u * 10
                    height: Math.max(title.implicitHeight, search.visible ? search.height : 0)
                    Row {
                        id: title
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: win.u * 2
                        PxIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "keyboard"
                            pixel: Math.max(1, Math.round(win.u / 2))
                        }
                        PxText {
                            anchors.verticalCenter: parent.verticalCenter
                            font.bold: true
                            text: I18n.t("Клавиши", "Shortcuts") + (Keybinds.theme ? "  ·  " + Keybinds.theme : "")
                        }
                        PxText {
                            anchors.verticalCenter: parent.verticalCenter
                            kind: "tiny"
                            dim: true
                            text: win.open ? I18n.t("Esc — закрыть · менять в Настройках → Клавиатура", "Esc closes · change them in Settings → Keyboard") : I18n.t("отпусти Win — исчезнет · Win+/ — оставить с поиском", "let Win go to hide · Win+/ keeps it, with a search")
                        }
                    }
                    PxField {
                        id: search
                        visible: win.open
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: win.u * 90
                        icon: "search"
                        placeholder: I18n.t("Найти действие или клавишу", "Find an action or a key")
                        onEdited: win.query = text
                        Component.onCompleted: if (win.open)
                            input.forceActiveFocus()
                        Keys.onEscapePressed: KeySheet.close()
                    }
                }

                Flickable {
                    id: flick
                    x: win.u * 5
                    anchors.top: head.bottom
                    anchors.topMargin: win.u * 4
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: win.u * 5
                    width: parent.width - win.u * 10
                    contentHeight: cards.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    // masonry by hand: each card goes into the shortest of the columns
                    Item {
                        id: cards
                        width: flick.width
                        readonly property int cols: Math.max(1, Math.floor((width + gap) / (win.u * 120 + gap)))
                        readonly property int gap: win.u * 4
                        readonly property real colW: (width - gap * (cols - 1)) / cols
                        property var heights: []
                        implicitHeight: heights.length ? Math.max.apply(null, heights) : 0
                        function relayout() {
                            const h = new Array(cols).fill(0);
                            for (let i = 0; i < rep.count; i++) {
                                const c = rep.itemAt(i);
                                if (!c)
                                    continue;
                                let k = 0;
                                for (let j = 1; j < cols; j++)
                                    if (h[j] < h[k])
                                        k = j;
                                c.x = k * (colW + gap);
                                c.y = h[k];
                                h[k] += c.height + gap;
                            }
                            heights = h.map(v => Math.max(0, v - gap));
                        }
                        onColsChanged: Qt.callLater(relayout)
                        onWidthChanged: Qt.callLater(relayout)

                        Repeater {
                            id: rep
                            model: win.groups
                            onItemAdded: Qt.callLater(cards.relayout)
                            onItemRemoved: Qt.callLater(cards.relayout)

                            Column {
                                id: card
                                required property var modelData
                                width: cards.colW
                                spacing: win.u
                                onHeightChanged: Qt.callLater(cards.relayout)
                                PxText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    font.bold: true
                                    color: Theme.accent
                                    text: card.modelData.title
                                }
                                Repeater {
                                    model: card.modelData.rows
                                    Item {
                                        id: row
                                        required property var modelData
                                        width: card.width
                                        height: Math.max(cap.height, lab.implicitHeight) + 2
                                        // the key, as a little keycap
                                        Rectangle {
                                            id: cap
                                            width: capText.implicitWidth + win.u * 3
                                            height: capText.implicitHeight + win.u
                                            color: Theme.sunken
                                            border.width: 1
                                            border.color: Theme.edge
                                            PxText {
                                                id: capText
                                                anchors.centerIn: parent
                                                kind: "tiny"
                                                text: row.modelData.keys
                                            }
                                        }
                                        PxText {
                                            id: lab
                                            anchors.left: cap.right
                                            anchors.leftMargin: win.u * 2
                                            anchors.right: parent.right
                                            anchors.verticalCenter: cap.verticalCenter
                                            elide: Text.ElideRight
                                            text: row.modelData.label
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                PxText {
                    anchors.centerIn: parent
                    visible: !win.groups.length
                    dim: true
                    text: Keybinds.loaded ? I18n.t("Ничего не нашлось", "Nothing found") : I18n.t("Читаю клавиши…", "Reading the keys…")
                }
            }
            RightClickGuard {}
        }
    }
}
