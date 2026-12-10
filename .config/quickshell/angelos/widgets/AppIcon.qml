import QtQuick
import Quickshell
import qs.config
import qs.services

// App icon by app-id / icon name; falls back to a pixel window.
Item {
    id: root

    property string appId: ""
    property string iconName: ""
    property int size: Theme.u * 8
    property string tint: "off"   // off | mono | accent
    // on the hell bar: the circle's sprite ramp instead (HellBarTint), so no app icon turns
    // into a blot or sinks into the plate
    property bool hellBar: false
    layer.enabled: hellBar
    layer.effect: HellBarTint {}

    // the window's pid, when known: services/AppLookup finds a flatpak or a launched .desktop by it
    property int pid: 0
    // (services/AppLookup: the one resolver, kept per app — the entries may come after the icon
    // at a restart: it looks again once they're in)
    readonly property string resolved: AppLookup.icon(appId, pid, iconName)

    implicitWidth: size
    implicitHeight: size

    TintedImage {
        anchors.fill: parent
        visible: root.resolved !== ""
        source: root.resolved
        size: root.size
        mode: root.hellBar ? "off" : root.tint
    }
    PxIcon {
        anchors.centerIn: parent
        visible: root.resolved === ""
        name: Theme.desktop10 ? "app" : "window"
        pixel: Math.max(1, Math.floor(root.size / 10))
    }
}
