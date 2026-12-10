import QtQuick
import qs.config

// The wheel on a list glides, as Windows' does: a notch eases the list a step on and the next
// notches add up while it is still going, where Qt's Flickable jumps a notch at a time. A
// touchpad moves it with the fingers. Laid over the Flickable (anchors.fill: it), it takes the
// wheel only: the clicks and the hover go on to the list under it.
Item {
    id: root

    required property Flickable flick
    // what a notch scrolls (Windows: three lines)
    property real step: 120
    property real goal: 0
    visible: flick.visible

    function clamp(y) {
        return Math.max(flick.originY, Math.min(flick.originY + flick.contentHeight - flick.height, y));
    }

    NumberAnimation {
        id: glide
        target: root.flick
        property: "contentY"
        duration: Motion.ms(280)
        easing.type: Easing.OutCubic
    }

    WheelHandler {
        // (without AllDevices a real mouse wheel never gets here on Wayland)
        acceptedDevices: PointerDevice.AllDevices
        target: null
        enabled: root.flick.contentHeight > root.flick.height
        onWheel: e => {
            const f = root.flick;
            if (e.pixelDelta.y !== 0) {
                glide.stop();
                f.contentY = root.clamp(f.contentY - e.pixelDelta.y);
                return;
            }
            if (e.angleDelta.y === 0)
                return;
            root.goal = root.clamp((glide.running ? root.goal : f.contentY) - e.angleDelta.y / 120 * root.step);
            glide.stop();
            glide.from = f.contentY;
            glide.to = root.goal;
            glide.start();
        }
    }
}
