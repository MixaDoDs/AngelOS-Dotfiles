import QtQuick
import qs.widgets

// A button of the island's ear (IslandEar): its name goes to the ear's hint (host) while the pointer is on it
PxButton {
    id: b
    property var host
    property string tip
    compact: true
    flat: !checked
    onHoveredChanged: {
        if (hovered)
            host.hint = b.tip;
        else if (host.hint === b.tip)
            host.hint = "";
    }
    onTipChanged: if (hovered)
        host.hint = b.tip
}
