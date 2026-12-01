pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.widgets

// The lock screen's notifications (Settings → Lock → Notifications): what came while it was
// locked, a stack under the indicators (top right), the same over every look — grouped by app,
// the newest on top, as an iPhone's lock screen has them (the owner, 24.11: one common stack).
// A card says the app and who (the summary); its text only with Config.lock.notifsText, and on
// air (OBS streaming or recording) neither who nor what: the lock is on the stream then. Anyone
// at the computer sees this screen — no face to unlock it for, so no text by default.
// A click: opened once unlocked (Notifs.afterUnlock — the app's own action, its window in front);
// a group of several opens up first. Swiped aside or ✕: gone, from the history too.
// Fills the height it is given; what doesn't fit is "N more".
Item {
    id: root

    required property var lockScope
    property bool preview: false
    readonly property bool onAir: StreamMode.onAir
    readonly property bool withText: Config.lock.notifsText && !onAir
    // the preview: the last few, so there is something to see
    readonly property var items: preview ? Notifs.history.slice(0, 6).filter(h => !previewGone.includes(h.hid)) : Notifs.history.filter(h => h.time > lockScope.lockedAt)
    property var previewGone: []        // swiped away in the preview: hidden there, kept in the history
    // [{app, icon, list}], the group with the newest first
    readonly property var groups: {
        const by = {}, order = [];
        for (const h of items) {
            const key = h.appName || "?";
            if (!by[key]) {
                by[key] = {
                    "app": key,
                    "icon": h.icon,
                    "list": []
                };
                order.push(key);
            }
            by[key].list.push(h);
        }
        return order.map(k => by[k]);
    }
    property string opened: ""          // the app whose group is open
    readonly property int gap: Theme.u * 3
    readonly property int cardH: Theme.u * (withText ? 27 : 21)
    // the rows: a group as one card (its newest; the others stacked under), an open group as all
    readonly property var rows: {
        const out = [];
        for (const g of groups) {
            if (g.app === opened && g.list.length > 1)
                g.list.forEach((h, i) => out.push({
                        "group": g,
                        "entry": h,
                        "first": i === 0,
                        "open": true
                    }));
            else
                out.push({
                    "group": g,
                    "entry": g.list[0],
                    "first": true,
                    "open": false
                });
        }
        return out;
    }
    readonly property int fits: Math.max(1, Math.floor((height + gap) / (cardH + Theme.u * 3 + gap)))
    readonly property var shownRows: rows.length > fits ? rows.slice(0, fits - 1) : rows
    readonly property int more: rows.slice(shownRows.length).reduce((n, r) => n + (r.open ? 1 : r.group.list.length), 0)

    visible: items.length > 0
    onGroupsChanged: if (!groups.some(g => g.app === opened))
        opened = ""

    function who(h) {
        return onAir ? Notifs.hushText : h.summary || h.appName;
    }
    function dismiss(row) {
        const gone = row.open ? [row.entry] : row.group.list;
        for (const h of gone) {
            if (Notifs.afterUnlock && Notifs.afterUnlock.hid === h.hid)
                Notifs.afterUnlock = null;
            if (!preview)
                Notifs.removeHistory(h.hid);
        }
        if (preview)
            previewGone = previewGone.concat(gone.map(h => h.hid));
    }

    Column {
        width: parent.width
        spacing: root.gap
        Repeater {
            model: root.shownRows
            Item {
                id: row
                required property var modelData
                readonly property var entry: modelData.entry
                readonly property int count: modelData.open ? 1 : modelData.group.list.length
                readonly property bool picked: !!Notifs.afterUnlock && Notifs.afterUnlock.hid === entry.hid
                width: root.width
                // a group of several: two plates peek out under it, as an iPhone stacks them
                height: root.cardH + (count > 1 ? Theme.u * 3 : 0)

                Repeater {
                    model: Math.min(2, row.count - 1)
                    PxBox {
                        required property int index
                        x: Theme.u * (3 + index * 3)
                        y: Theme.u * (index + 1) * 1.5
                        z: -1 - index
                        width: row.width - x * 2
                        height: root.cardH
                        color: Qt.alpha(Theme.face, 0.6 - index * 0.2)
                    }
                }
                PxBox {
                    id: card
                    width: row.width
                    height: root.cardH
                    x: swipe.active ? swipe.translation.x : 0
                    opacity: 1 - Math.min(0.7, Math.abs(x) / width)
                    Behavior on x {
                        enabled: !swipe.active
                        NumberAnimation {
                            duration: Motion.ms(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                    color: row.picked ? Theme.mix(Theme.face, Theme.accent, 0.25) : Qt.alpha(Theme.face, 0.9)
                    edgeColor: row.picked ? Theme.accent : Theme.edge

                    AppIcon {
                        id: icon
                        x: Theme.u * 4
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: row.entry.icon || ""
                        size: Theme.u * 11
                    }
                    Column {
                        anchors.left: icon.right
                        anchors.leftMargin: Theme.u * 4
                        anchors.right: close.left
                        anchors.rightMargin: Theme.u * 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.u
                        Item {
                            width: parent.width
                            height: appText.implicitHeight
                            PxText {
                                id: appText
                                width: parent.width - timeText.implicitWidth - Theme.u * 3
                                text: row.modelData.group.app + (row.count > 1 ? "  ·  " + row.count : "")
                                kind: "tiny"
                                dim: true
                                elide: Text.ElideRight
                            }
                            PxText {
                                id: timeText
                                anchors.right: parent.right
                                text: row.picked ? I18n.t("откроется после входа", "opens once unlocked") : Qt.formatTime(new Date(row.entry.time), "HH:mm")
                                kind: "tiny"
                                dim: !row.picked
                                color: row.picked ? Theme.accent : Theme.textDim
                            }
                        }
                        PxText {
                            width: parent.width
                            text: root.who(row.entry)
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        PxText {
                            visible: root.withText && text !== ""
                            width: parent.width
                            text: String(row.entry.body || "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
                            kind: "tiny"
                            elide: Text.ElideRight
                        }
                    }
                    PxButton {
                        id: close
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.u * 2
                        anchors.verticalCenter: parent.verticalCenter
                        compact: true
                        flat: true
                        icon: "close"
                        opacity: hover.hovered ? 1 : 0
                        onClicked: root.dismiss(row.modelData)
                    }
                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        // a closed group of several opens up; a card: opened once unlocked (again: not)
                        onTapped: {
                            if (!row.modelData.open && row.count > 1)
                                root.opened = row.modelData.group.app;
                            else
                                Notifs.afterUnlock = row.picked ? null : row.entry;
                        }
                    }
                    DragHandler {
                        id: swipe
                        target: null
                        xAxis.enabled: true
                        yAxis.enabled: false
                        // translation is back at 0 by the release: the last one seen decides
                        property real dx: 0
                        onTranslationChanged: if (active)
                            dx = translation.x
                        onActiveChanged: {
                            if (!active && Math.abs(dx) > card.width * 0.35)
                                root.dismiss(row.modelData);
                            dx = 0;
                        }
                    }
                }
            }
        }
        // the open group closes again
        PxButton {
            visible: root.opened !== ""
            anchors.right: parent.right
            compact: true
            flat: true
            icon: "arrowUp"
            text: I18n.t("Свернуть", "Collapse")
            onClicked: root.opened = ""
        }
        PxText {
            visible: root.more > 0
            anchors.right: parent.right
            text: I18n.t("ещё ", "") + root.more + I18n.t("", " more")
            kind: "tiny"
            dim: true
        }
    }
}
