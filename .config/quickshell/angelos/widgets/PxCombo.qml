import QtQuick
import QtQuick.Templates as T
import qs.config
import qs.services
import "A11y.js" as A11y

// Dropdown. model: array of strings or {label, value, icon}.
Item {
    id: root
    // inside the P5 settings window: its colours (Theme.tone)
    readonly property bool p5: settingsSkin === "p5"

    property var model: []
    property var currentValue
    property string placeholder: "—"
    readonly property string settingsSkin: Theme.settingsSkinFor(root.parent)
    // the P5 settings window draws like the classic look, in its own colours
    readonly property bool classicLike: settingsSkin === "classic" || settingsSkin === "p5"
    // the Golden Gate skin's System Settings: a Mac pop-up button (the value and ⌃⌄), a glass menu
    readonly property bool mac: settingsSkin === "goldengate"
    signal activated(var value)

    Accessible.role: Accessible.ComboBox
    Accessible.name: A11y.rowLabel(root)
    Accessible.description: currentLabel
    Accessible.focusable: true
    Accessible.onPressAction: popup.opened ? popup.close() : popup.open()
    Keys.enabled: activeFocusOnTab
    Keys.onReturnPressed: popup.open()
    Keys.onEnterPressed: popup.open()
    Keys.onSpacePressed: popup.open()

    function choose(picked) {
        // Keep the owner's binding when it accepts the value (issue #15).
        activated(picked);
        if (currentValue !== picked)
            currentValue = picked;
        popup.close();
    }
    Rectangle {
        anchors.fill: parent
        z: 1
        visible: root.activeFocusOnTab && root.activeFocus
        color: "transparent"
        border.width: 2
        border.color: Theme.accent
    }

    readonly property var items: (model || []).map(m => typeof m === "object" ? m : {
                label: String(m),
                value: m
            })
    readonly property int currentIndex: items.findIndex(i => i.value === currentValue)
    readonly property string currentLabel: currentIndex >= 0 ? items[currentIndex].label : placeholder

    // in a box marked fixedWidth (SettingRow's control column) no wider than it, as PxSegmented
    implicitWidth: parent && parent.fixedWidth === true ? Math.min(Theme.u * 100, parent.width) : Theme.u * 100
    implicitHeight: mac ? GoldenGate.px(28) : Theme.sizeBody + Theme.u * 10

    PxBox {
        anchors.fill: parent
        visible: root.classicLike
        sunken: true
        color: Theme.toneOf(root.settingsSkin, "sunken")
    }
    Rectangle {
        visible: root.mac
        anchors.fill: parent
        radius: GoldenGate.px(7)
        color: GoldenGate.dark ? Qt.rgba(1, 1, 1, mouse.containsMouse ? 0.18 : 0.12) : mouse.containsMouse ? "#fafafa" : "#ffffff"
        border.width: 1
        border.color: GoldenGate.separator
        Column {
            anchors.right: parent.right
            anchors.rightMargin: GoldenGate.px(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: -GoldenGate.px(4)
            MacIcon {
                name: "chevron-up"
                size: GoldenGate.px(11)
                stroke: 2.6
                color: GoldenGate.secondaryLabel
            }
            MacIcon {
                name: "chevron-down"
                size: GoldenGate.px(11)
                stroke: 2.6
                color: GoldenGate.secondaryLabel
            }
        }
    }
    Rectangle {
        visible: !root.classicLike && !root.mac
        anchors.fill: parent
        radius: root.settingsSkin === "stream" ? Theme.u * 2 : 0
        color: root.settingsSkin === "stream" ? Theme.streamPanel : Theme.windoseSticker
        border.width: Math.max(1, Theme.u / 2)
        border.color: root.settingsSkin === "stream" ? Theme.streamLive : Theme.windoseLine
    }
    PxText {
        anchors.left: parent.left
        anchors.right: arrow.left
        anchors.leftMargin: Theme.u * 5
        anchors.verticalCenter: parent.verticalCenter
        text: root.currentLabel
        elide: Text.ElideRight
    }
    PxBox {
        id: arrow
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: Theme.u * 2
        width: height
        sunken: mouse.pressed
        visible: root.classicLike
        PxIcon {
            anchors.centerIn: parent
            name: "arrowDown"
            pixel: Math.max(1, Theme.u - 1)
        }
    }
    PxIcon {
        visible: !root.classicLike && !root.mac
        anchors.centerIn: arrow
        name: "arrowDown"
        ink: root.settingsSkin === "stream" ? Theme.streamLive : Theme.windoseInk
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: popup.opened ? popup.close() : popup.open()
    }

    T.Popup {
        id: popup
        y: root.height
        width: root.width
        height: Math.min(list.contentHeight + Theme.u * 4, Theme.u * 150)
        // kept inside the window: near the bottom of Settings a long list (apps for a
        // shortcut) was cut off by the window edge and its last entries never showed (#80)
        margins: Theme.u * 2
        padding: Theme.u * 2
        modal: false
        focus: true
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
        onOpened: if (root.activeFocusOnTab) {
            list.currentIndex = Math.max(0, root.currentIndex);
            list.forceActiveFocus();
        }

        background: Item {
            PxBox {
                anchors.fill: parent
                visible: !root.mac
                color: Theme.toneOf(root.settingsSkin, "face")
                shadow: true
            }
            MacGlass {
                anchors.fill: parent
                visible: root.mac
                radius: GoldenGate.px(10)
                fill: GoldenGate.glass(0.3)
            }
        }
        contentItem: ListView {
            id: list
            clip: true
            model: root.items
            keyNavigationEnabled: root.activeFocusOnTab
            Keys.enabled: root.activeFocusOnTab
            Keys.onReturnPressed: chooseCurrent()
            Keys.onEnterPressed: chooseCurrent()
            Keys.onSpacePressed: chooseCurrent()
            Keys.onEscapePressed: {
                popup.close();
                root.forceActiveFocus();
            }
            function chooseCurrent() {
                if (currentIndex >= 0 && currentIndex < count) {
                    root.choose(root.items[currentIndex].value);
                    root.forceActiveFocus();
                }
            }
            boundsBehavior: Flickable.StopAtBounds
            // a long list scrolls: show that it does
            T.ScrollIndicator.vertical: T.ScrollIndicator {
                active: list.contentHeight > list.height
                contentItem: Rectangle {
                    implicitWidth: Theme.u * 2
                    color: Theme.toneOf(root.settingsSkin, "text")
                    opacity: 0.5
                    visible: parent.active
                }
            }
            delegate: Rectangle {
                id: opt
                required property var modelData
                required property int index
                readonly property bool highlighted: optMouse.containsMouse || (list.activeFocus && root.activeFocusOnTab && list.currentIndex === index)
                width: list.width
                height: Theme.sizeBody + Theme.u * 7
                radius: root.mac ? GoldenGate.px(6) : 0
                color: highlighted ? (root.mac ? GoldenGate.accent : Theme.select) : index === root.currentIndex && !root.mac ? Theme.toneOf(root.settingsSkin, "faceAlt") : "transparent"
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.u * 4
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    spacing: Theme.u * 3
                    PxIcon {
                        visible: !!opt.modelData.icon
                        name: opt.modelData.icon || "heart"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    PxText {
                        text: opt.modelData.label
                        color: opt.highlighted ? Theme.selectText : Theme.toneOf(root.settingsSkin, "text")
                    }
                }
                MouseArea {
                    id: optMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.choose(opt.modelData.value)
                }
            }
        }
    }
}
