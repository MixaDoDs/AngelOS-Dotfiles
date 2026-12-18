import QtQuick
import qs.config
import qs.services
import qs.widgets

// The search box's inside (Desktop10SearchPanel's foot, Desktop10Search's over the taskbar):
// the magnifier, the text, «Type here to search» while empty; it types into `panel`.
Item {
    id: root

    required property Item panel
    function focusText() {
        field.forceActiveFocus();
    }
    Connections {
        target: root.panel
        function onTextReset(t) {
            field.text = t;
            field.cursorPosition = t.length;
        }
    }

    PxIcon {
        id: lens
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        name: "search"
        pixel: 2
        ink: Theme.text
    }
    TextInput {
        renderType: TextInput.NativeRendering
        font.hintingPreference: Font.PreferFullHinting
        id: field
        x: lens.x + lens.width + 10
        width: parent.width - x - 12
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: "#ffffff"
        font.family: Theme.fontBody
        font.pixelSize: 13
        onTextEdited: root.panel.typed(text)
        Keys.onPressed: e => root.panel.key(e)
        PxText {
            visible: field.text === ""
            anchors.verticalCenter: parent.verticalCenter
            text: I18n.t("Введите здесь текст для поиска", "Type here to search")
            font.pixelSize: 13
            color: Theme.textDim
        }
    }
}
