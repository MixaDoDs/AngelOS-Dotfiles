import QtQuick
import qs.config

// Row of toggle buttons; model: [{label, value, icon}]. In a settings row (a parent with
// fixedWidth, SettingRow's control column) the buttons wrap onto the next line when they don't
// fit (big fonts, a big art pixel) instead of running out of it.
Flow {
    id: root

    property var model: []
    property var currentValue
    property real buttonWidthLimit: 0
    property bool balanceFour: false
    property bool keyboard: false
    property bool flatChrome: false
    signal activated(var value)

    spacing: Theme.u * 2
    readonly property var measurements: {
        let total = 0;
        let widest = 0;
        let count = 0;
        for (const child of children) {
            if (!child.visible || child.checkable === undefined)
                continue;
            total += child.implicitWidth;
            widest = Math.max(widest, child.implicitWidth);
            count++;
        }
        return { total: total + Math.max(0, count - 1) * spacing, widest, count };
    }
    readonly property real natural: measurements.total
    // Keep a complete row when it fits. A wrapped set of four reads in pairs.
    readonly property real balancedWidth: {
        if (!balanceFour || measurements.count !== 4 || width >= natural)
            return 0;
        const half = Math.floor((width - spacing) / 2);
        return half >= measurements.widest ? half : width;
    }
    width: parent && parent.fixedWidth === true ? Math.min(natural, parent.width) : natural

    Repeater {
        model: root.model
        PxButton {
            required property var modelData
            activeFocusOnTab: root.keyboard
            flatChrome: root.flatChrome
            maxWidth: root.buttonWidthLimit
            width: root.balancedWidth > 0 ? root.balancedWidth : implicitWidth
            text: modelData.label || ""
            icon: modelData.icon || ""
            checked: root.currentValue === modelData.value
            onClicked: {
                // the owner's binding (currentValue: Config.x, onActivated: Config.x = v)
                // updates it; assigning here first would break that binding and leave a
                // stale pick when the value later changes elsewhere (issue #15)
                const picked = modelData.value;
                root.activated(picked);
                if (root.currentValue !== picked)
                    root.currentValue = picked;
            }
        }
    }
}
