pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.services

// One taskbar per screen. The Golden Gate skin has a menu bar and a Dock of its own instead
// (modules/mac/MacDesktop).
Variants {
    // Desktop 10: only on the main screen unless Taskbar → «Show taskbar on all displays» (Windows 10's switch)
    model: GoldenGate.on || Serp.on || Shell.desktopHeld ? [] : Theme.desktop10 && !Config.desktop10Appearance.taskbarAllDisplays ? (Shell.primaryScreen ? [Shell.primaryScreen] : []) : Shell.screens.filter(s => !Config.bar.screens || Config.bar.screens.length === 0 || Config.bar.screens.includes(s.name))

    TaskbarWindow {}
}
