import QtQuick
import qs.config
import qs.services  // serp-skin

// Text with pixel-font defaults. kind: tiny | body | title | big | huge | mono
// In the grimoire's window (Theme.scriptWindows) it is handwritten instead (Theme.fontScript).
// In the Golden Gate skin's System Settings (Theme.macWindow), and under any host that puts
// settingsSkin "goldengate" on its content (plugin hosts in the Mac look: services/Skin), it is
// set in the skin's font at macOS's sizes: body 13, tiny 11, title 15, big 22, huge 26.
Text {
    property string kind: "body"
    property bool dim: false
    readonly property bool script: Theme.scriptWindows.length > 0 && Theme.scriptWindows.includes(Window.window) && kind !== "mono"
    // inside the P5 settings window: ink on paper
    readonly property bool p5: Theme.p5For(parent)
    readonly property bool mac: (Theme.macWindow !== null && Window.window === Theme.macWindow) || Theme.settingsSkinFor(parent) === "goldengate"
    readonly property int basePx: mac ? Math.round(Theme.fs * (kind === "tiny" ? 11 : kind === "mono" ? 12 : kind === "title" ? 15 : kind === "big" ? 22 : kind === "huge" ? 26 : 13)) : kind === "tiny" ? Theme.sizeTiny : kind === "mono" ? Theme.sizeMono : kind === "title" ? Theme.sizeTitle : kind === "big" ? Theme.sizeBig : kind === "huge" ? Theme.sizeHuge : Theme.sizeBody

    // the P5 window's text in its own narrow face (Theme.fontP5Body), a size larger
    readonly property bool p5Body: p5 && !script && (kind === "body" || kind === "tiny")
    color: Serp.on && mac ? (dim ? Serp.subtext1 : Serp.text) : dim ? (p5 ? Theme.p5Dim : Theme.textDim) : (p5 ? Theme.p5Black : Theme.text)  // serp-skin
    font.family: script ? Theme.fontScript : mac ? (Serp.on ? Serp.font : kind === "mono" ? Theme.macMono : Theme.macFont) : p5Body ? Theme.fontP5Body : kind === "body" ? Theme.fontBody : kind === "mono" ? Theme.fontMono : Theme.fontTitle  // serp-skin
    font.pixelSize: script ? Theme.scriptPx(Math.max(basePx, Theme.sizeTiny + 2)) : p5Body ? Theme.p5BodyPx(basePx) : basePx
    // (Desktop 10: Medium, not Regular — Inter's Regular drawn by Qt came out much thinner than
    // Segoe UI on Windows; the owner, 09.12: "a little thicker")
    font.weight: (mac && (kind === "title" || kind === "big" || kind === "huge")) || (p5 && kind !== "mono") ? Font.Bold : Theme.desktop10 && !mac && !script && kind !== "mono" ? Font.Medium : Font.Normal
    font.hintingPreference: mac || Theme.desktop10 ? Font.PreferVerticalHinting : Font.PreferFullHinting
    // a fractional screen scale (1.25, 1.5; the window's own ratio, the screen's is rounded up): the
    // pixel faces came out with soft grey edges (#119) — hard edges instead, a column now and then
    // a pixel wider. NativeRendering only (QtRendering ignores it)
    readonly property real dpr: Window.window ? Window.window.devicePixelRatio : 1
    readonly property bool fractional: Math.abs(dpr - Math.round(dpr)) > 0.01
    antialiasing: !(fractional && !script && !mac && !Theme.desktop10)
    readonly property bool zoomed: Theme.zoomedFor(parent)
    renderType: script || mac || Theme.desktop10 || zoomed ? Text.QtRendering : Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    // AutoText would render HTML found in window titles, track names or the
    // clipboard (<img src=…> even fetches remote images). Opt in per use.
    textFormat: Text.PlainText
}
