import QtQuick
import qs.config
import qs.services
import qs.widgets
import qs.modules.bar

PxButton {
    id: root

    // screen readers (widgets/A11y.js): what this icon is
    Accessible.name: I18n.t("Громкость", "Volume")
    Accessible.description: Audio.muted ? I18n.t("без звука", "muted") : Math.round(Audio.volume * 100) + "%"

    property bool above: true
    // the bubble over it (BarItem)
    readonly property string barTip: Audio.muted ? I18n.t("Без звука", "Muted") : I18n.t("Громкость ", "Volume ") + Math.round(Audio.volume * 100) + " %"
    property bool showPercent: true

    compact: true
    flat: true
    // Desktop 10: the speaker's waves follow the level, as Windows 10's
    icon: Audio.muted || Audio.volume <= 0.001 ? "speakerMute" : Theme.desktop10 ? (Audio.volume < 0.34 ? "speaker0" : Audio.volume < 0.67 ? "speaker1" : "speaker2") : "speaker"
    // the number only for a moment after the volume changes (the wheel, the keys, the mixer): it
    // slides out of the key and back in, the icon alone the rest of the time
    // (the hell bar keeps the number always)
    text: showPercent && !Theme.desktop10 && (told.running || barInk) ? Math.round(Audio.volume * 100) + "%" : ""
    checked: pop.visible
    clip: true
    Behavior on implicitWidth {
        NumberAnimation {
            duration: Motion.ms(140)
            easing.type: Easing.OutCubic
        }
    }
    Timer {
        id: told
        interval: 1600
    }
    // not for the sound coming up as the shell starts: only a second after the sink is there
    property bool armed: false
    Timer {
        running: Audio.ready && !root.armed
        interval: 1000
        onTriggered: root.armed = true
    }
    Connections {
        target: Audio
        enabled: root.armed
        function onVolumeChanged() {
            told.restart();
        }
        function onMutedChanged() {
            told.restart();
        }
    }
    onClicked: pop.toggle()
    onRightClicked: Audio.toggleMute()

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: w => Audio.step(w.angleDelta.y > 0 ? 0.02 : -0.02)
    }

    // built when the pointer comes to the button, gone a while after it closed (LazyPopup)
    // (Desktop 10: Windows 10's volume flyout instead of the mixer window)
    LazyPopup {
        id: pop
        panelId: Theme.desktop10 ? "desktop10-volume" : I18n.exe(I18n.t("звук", "audio"))
        anchorItem: root
        warm: root.hovered
        popup: Theme.desktop10 ? flyout : mixer
    }
    Component {
        id: mixer
        MixerPanel {
            anchorItem: root
            above: root.above
        }
    }
    Component {
        id: flyout
        Desktop10VolumeFlyout {
            anchorItem: root
            above: root.above
        }
    }
}
