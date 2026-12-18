pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.widgets

// One picture in the wallpaper picker (WallPickerWindow: «Недавние» and the folder's): a pointer
// on it shows it on the screen for a moment, a click picks it (the panel on the right: its
// effect, where it goes), a double click puts it up at once. A recent one may be a scene the
// networks made: it stands as its picture, with its effect's mark.
Item {
    id: card

    required property string modelData
    readonly property string picture: SceneMaker.pictureOf(modelData)
    readonly property string effect: SceneMaker.effectOf(modelData)
    readonly property var made: SceneMaker.variantsOf(picture)
    readonly property bool picked: WallPicker.selected !== "" && WallPicker.selected === picture
    readonly property bool up: SceneMaker.pictureOf(WallPicker.current) === picture || Wallpapers.sameSet(WallPicker.current, picture)
    readonly property int u: Theme.u
    height: Math.round(width * 9 / 16)

    PxBox {
        anchors.fill: parent
        anchors.margins: card.u
        sunken: true
        edgeColor: card.picked || mouse.containsMouse ? Theme.accent : Theme.edge
        Image {
            anchors.fill: parent
            anchors.margins: 1
            readonly property string full: Wallpapers.display(Wallpapers.pick(card.picture, WallPicker.screenName))
            // its small copy made once (Wallpapers.thumbFor), not the picture decoded at every opening
            readonly property string shown: Wallpapers.thumbFor(full)
            source: shown ? "file://" + shown : ""
            // a fixed small decode: a card born with no width yet asked for the whole picture
            sourceSize: Qt.size(320, 180)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            // too big for Qt: a fitted copy (Wallpapers.fit), as the settings' grid did
            onStatusChanged: if (status === Image.Error && shown === full)
                Wallpapers.fit(Wallpapers.pick(card.picture, WallPicker.screenName))
        }
        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: card.picked ? card.u * 2 : mouse.containsMouse ? card.u : 0
            border.color: Theme.accent
        }
        PxIcon {
            visible: card.up
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: card.u * 2
            name: "heart"
        }
        // its effects in words (the pixel font has no ✂ ◈): a hand-made scene, the ones the networks
        // made (the recent card: the one it was put up with)
        PxBox {
            id: markBox
            readonly property var words: ({
                    "depth": I18n.t("вырез", "cut"),
                    "parallax": I18n.t("слои", "layers"),
                    "spatial": "3D"
                })
            readonly property string marks: Wallpapers.videoOf(card.picture) ? I18n.t("видео", "video") : Wallpapers.sceneOf(card.picture) ? I18n.t("сцена", "scene") : card.modelData !== card.picture ? words[card.effect] || "" : ["depth", "parallax", "spatial"].filter(m => !!card.made[m]).map(m => words[m]).join(" · ")
            visible: marks !== ""
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: card.u * 2
            width: markText.implicitWidth + card.u * 3
            height: markText.implicitHeight + card.u
            color: Qt.alpha(Theme.face, 0.85)
            PxText {
                id: markText
                anchors.centerIn: parent
                kind: "tiny"
                text: markBox.marks
            }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: if (containsMouse)
            WallPicker.hoverLook(card.modelData)
        onClicked: WallPicker.select(card.modelData)
        // the first click picked it (with the effect it is up with): that goes up
        onDoubleClicked: WallPicker.applySelected()
    }
}
