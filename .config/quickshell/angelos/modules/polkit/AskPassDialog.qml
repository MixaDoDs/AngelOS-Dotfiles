pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import qs.widgets

// The keyring's and GPG's password questions (services/AskPass), dressed as the polkit dialog
// beside it: one at a time, the rest wait. A new keyring's password is typed twice.
Scope {
    id: root
    readonly property var q: AskPass.current
    readonly property bool needsSecret: !!q && q.kind === "password"
    readonly property bool twice: needsSecret && !!q.newPassword
    readonly property bool mismatch: twice && again.text !== "" && again.text !== field.text
    property bool choiceOn: false

    function submit() {
        if (!q)
            return;
        if (twice && (field.text === "" || field.text !== again.text))
            return;
        AskPass.answer(true, field.text, choiceOn);
        field.text = "";
        again.text = "";
    }
    function cancel() {
        AskPass.answer(false, "", false);
        field.text = "";
        again.text = "";
    }

    PanelWindow {
        id: win
        screen: Shell.focusedScreen
        visible: !!root.q
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: Qt.alpha(Theme.shadow, 0.35)
        WlrLayershell.namespace: "angelos-askpass"
        WlrLayershell.layer: WlrLayer.Overlay
        // takes input: the password dialog
        WlrLayershell.keyboardFocus: visible ? (Shell.dev ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None
        onVisibleChanged: if (visible && root.needsSecret)
            field.focusField()

        Connections {
            target: AskPass
            // the next question in the queue: clean fields, the cursor in the first one
            function onCurrentChanged() {
                field.text = "";
                again.text = "";
                root.choiceOn = !!root.q && !!root.q.choiceChosen;
                if (root.needsSecret)
                    Qt.callLater(field.focusField);
            }
        }

        PxWindow {
            id: dialog
            anchors.centerIn: parent
            width: Theme.u * 200
            height: titleHeight + col.implicitHeight + Theme.pad * 2 + Theme.u * 8
            title: root.q && root.q.title ? root.q.title : root.q && root.q.source === "gpg" ? I18n.t("Ключ GPG", "GPG key") : I18n.t("Связка ключей", "Keyring")
            icon: root.q && root.q.source === "gpg" ? "fingerprint" : "lock"
            onCloseClicked: root.cancel()

            Column {
                id: col
                width: parent.width
                spacing: Theme.u * 4

                PxText {
                    visible: text !== ""
                    width: parent.width
                    font.bold: true
                    wrapMode: Text.Wrap
                    text: root.q ? root.q.message || "" : ""
                }
                PxText {
                    visible: text !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: root.q ? root.q.description || "" : ""
                }
                PxText {
                    visible: text !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: Theme.danger
                    text: root.q ? root.q.warning || "" : ""
                }
                PxField {
                    id: field
                    visible: root.needsSecret
                    keepFocus: root.needsSecret && !again.input.activeFocus
                    width: parent.width
                    password: true
                    placeholder: root.twice ? I18n.t("Новый пароль", "New password") : I18n.t("Пароль", "Password")
                    onAccepted: root.twice ? again.focusField() : root.submit()
                    onKeyPressed: e => {
                        if (e.key === Qt.Key_Escape) {
                            root.cancel();
                            e.accepted = true;
                        }
                    }
                }
                PxField {
                    id: again
                    visible: root.twice
                    width: parent.width
                    password: true
                    placeholder: I18n.t("Ещё раз", "Once more")
                    onAccepted: root.submit()
                    onKeyPressed: e => {
                        if (e.key === Qt.Key_Escape) {
                            root.cancel();
                            e.accepted = true;
                        }
                    }
                }
                PxText {
                    visible: root.mismatch
                    kind: "tiny"
                    color: Theme.danger
                    text: I18n.t("Пароли не совпадают", "The passwords don't match")
                }
                PxCheck {
                    id: choice
                    visible: !!root.q && !!root.q.choice
                    width: parent.width
                    text: root.q ? root.q.choice || "" : ""
                    checked: root.choiceOn
                    onToggled: c => root.choiceOn = c
                }
                Row {
                    anchors.right: parent.right
                    spacing: Theme.u * 4
                    PxButton {
                        visible: !!root.q && root.q.kind !== "message"
                        text: root.q && root.q.cancel ? root.q.cancel.replace("_", "") : I18n.t("Отмена", "Cancel")
                        onClicked: root.cancel()
                    }
                    PxButton {
                        accent: true
                        enabled: !root.twice || (field.text !== "" && field.text === again.text)
                        text: root.q && root.q.ok ? root.q.ok.replace("_", "") : "OK"
                        onClicked: root.submit()
                    }
                }
            }
        }
        RightClickGuard {}
    }
}
