pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.widgets

// Desktop 10's volume flyout, as Windows 10's: the output's name (a click lists the others to
// pick), the speaker that mutes, the slider and the number; «Volume mixer» opens the programs'
// own sliders under it. Opened by the speaker in the notification area (parts/Volume).
BarPopup {
    id: root

    panelId: "desktop10-volume"
    flatChrome: true
    contentWidth: 336
    contentHeight: col.implicitHeight

    property bool devices: false
    property bool mixer: false
    onVisibleChanged: if (!visible) {
        devices = false;
        mixer = false;
    }

    Column {
        id: col
        width: parent.width
        spacing: 4

        // the outputs to pick from (Windows 10: «Select playback device»)
        Column {
            visible: root.devices
            width: parent.width
            PxText {
                height: 32
                verticalAlignment: Text.AlignVCenter
                text: I18n.t("Выберите устройство воспроизведения", "Select playback device")
                font.pixelSize: 13
                color: Theme.textDim
            }
            Repeater {
                model: root.devices ? Audio.sinks : []
                Rectangle {
                    id: dev
                    required property var modelData
                    readonly property bool on: !!Audio.sink && Audio.sink.id === modelData.id
                    width: col.width
                    height: 40
                    color: devMouse.containsMouse ? Qt.alpha(Theme.text, 0.1) : on ? Qt.alpha(Theme.accent, 0.25) : "transparent"
                    PxText {
                        x: 12
                        width: parent.width - 24
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: Audio.nodeName(dev.modelData)
                        font.pixelSize: 13
                    }
                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Audio.setDefaultSink(dev.modelData);
                            root.devices = false;
                        }
                    }
                }
            }
        }

        // the output in use: its name, a chevron
        Rectangle {
            width: parent.width
            height: 36
            color: nameMouse.containsMouse ? Qt.alpha(Theme.text, 0.08) : "transparent"
            PxText {
                x: 4
                width: parent.width - 40
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: Audio.nodeName(Audio.sink)
                font.pixelSize: 13
            }
            PxIcon {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                name: root.devices ? "arrowDown" : "arrowUp"
                pixel: 1
                ink: Theme.text
            }
            MouseArea {
                id: nameMouse
                anchors.fill: parent
                enabled: Audio.sinks.length > 1
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.devices = !root.devices
            }
        }

        // the speaker (mute), the slider, the number
        Item {
            width: parent.width
            height: 48
            Rectangle {
                id: mute
                width: 40
                height: 40
                anchors.verticalCenter: parent.verticalCenter
                color: muteMouse.containsMouse ? Qt.alpha(Theme.text, 0.1) : "transparent"
                PxIcon {
                    anchors.centerIn: parent
                    name: Audio.muted || Audio.volume <= 0.001 ? "speakerMute" : Audio.volume < 0.34 ? "speaker0" : Audio.volume < 0.67 ? "speaker1" : "speaker2"
                    pixel: 2
                    ink: Theme.text
                }
                MouseArea {
                    id: muteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Audio.toggleMute()
                }
            }
            PxSlider {
                x: mute.width + 8
                width: parent.width - x - number.width - 12
                anchors.verticalCenter: parent.verticalCenter
                flatChrome: true
                showValue: false
                from: 0
                to: 1
                value: Math.min(1, Audio.volume)
                onMoved: v => Audio.setVolume(v)
            }
            PxText {
                id: number
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                horizontalAlignment: Text.AlignRight
                text: String(Math.round(Audio.volume * 100))
                font.pixelSize: 22
            }
        }

        // the programs' own volumes (Windows 10's mixer, here in the flyout)
        Column {
            visible: root.mixer
            width: parent.width
            spacing: 2
            PxText {
                visible: Audio.appStreams.length === 0
                text: I18n.t("Сейчас ничего не играет", "Nothing is playing")
                font.pixelSize: 12
                color: Theme.textDim
            }
            Repeater {
                model: root.mixer ? Audio.appStreams : []
                Item {
                    id: app
                    required property var modelData
                    width: col.width
                    height: 44
                    PxText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: Audio.streamName(app.modelData)
                        font.pixelSize: 12
                        color: Theme.textDim
                    }
                    PxSlider {
                        y: 18
                        width: parent.width
                        flatChrome: true
                        from: 0
                        to: 1
                        value: app.modelData.audio ? app.modelData.audio.volume : 0
                        valueScale: 100
                        suffix: "%"
                        onMoved: v => {
                            if (app.modelData.audio)
                                app.modelData.audio.volume = v;
                        }
                    }
                }
            }
        }
        PxText {
            text: root.mixer ? I18n.t("Скрыть микшер", "Hide mixer") : I18n.t("Микшер громкости", "Volume mixer")
            font.pixelSize: 13
            color: linkMouse.containsMouse ? Theme.text : Theme.dark ? Theme.mix(Theme.accent, "#ffffff", 0.45) : Theme.accent
            MouseArea {
                id: linkMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.mixer = !root.mixer
            }
        }
    }
}
