import QtQuick
import QtTest
import "../../modules/background" as Desktop

Item {
    width: 240
    height: 180
    property int rightClicks: 0

    Desktop.DesktopSelection {
        id: selection
        anchors.fill: parent
        accent: "steelblue"
        onMenu: (x, y) => parent.rightClicks++
    }

    Item {
        x: 150
        width: 90
        height: parent.height

        MouseArea {
            anchors.fill: parent
            anchors.rightMargin: 60
        }
    }

    SignalSpy { id: changed; target: selection; signalName: "areaChanged" }
    SignalSpy { id: cleared; target: selection; signalName: "cleared" }

    TestCase {
        name: "DesktopMarquee"
        when: windowShown

        function init() {
            changed.clear();
            cleared.clear();
        }

        function test_clickAndRightClick() {
            const previous = selection.parent.rightClicks;
            mouseClick(selection, 40, 35, Qt.RightButton);
            compare(selection.parent.rightClicks, previous + 1);
            compare(cleared.count, 0);
            mouseClick(selection, 40, 35);
            compare(cleared.count, 1);
            compare(changed.count, 0);
        }

        function test_reverseDrag() {
            mousePress(selection, 120, 110);
            mouseMove(selection, 118, 110);
            compare(changed.count, 0);
            mouseMove(selection, 40, 35);
            compare(changed.signalArguments[0][0], Qt.rect(40, 35, 80, 75));
            verify(selection.active);
            mouseRelease(selection, 40, 35);
            verify(!selection.active);
            compare(cleared.count, 0);
        }

        function test_pressOnOccupiedArea() {
            mousePress(selection, 170, 110);
            mouseMove(selection, 40, 35);
            mouseRelease(selection, 40, 35);
            compare(changed.count, 0);
            compare(cleared.count, 0);
        }

        function test_pressThroughTransparentItem() {
            mousePress(selection, 210, 110);
            mouseMove(selection, 165, 90);
            verify(selection.active);
            compare(changed.signalArguments[0][0], Qt.rect(165, 90, 45, 20));
            mouseMove(selection, 40, 35);
            verify(selection.active);
            compare(changed.signalArguments[1][0], Qt.rect(40, 35, 170, 75));
            mouseRelease(selection, 40, 35);
        }

        function test_startAgainAfterCancel() {
            mousePress(selection, 120, 110);
            mouseMove(selection, 40, 35);
            verify(selection.active);
            selection.cancel();
            verify(!selection.active);
            mouseMove(selection, 20, 10);
            mouseRelease(selection, 20, 10);
            verify(!selection.active);
            compare(cleared.count, 1);
            mousePress(selection, 120, 110);
            mouseMove(selection, 40, 35);
            verify(selection.active);
            mouseRelease(selection, 40, 35);
        }

        function test_reducedMotionClearsTheFrameOnRelease() {
            selection.animate = false;
            const before = grabImage(selection).pixel(20, 20);
            mousePress(selection, 20, 20);
            mouseMove(selection, 70, 70);
            const drawn = grabImage(selection).pixel(20, 20);
            mouseRelease(selection, 70, 70);
            const released = grabImage(selection).pixel(20, 20);
            selection.animate = true;
            verify(!Qt.colorEqual(drawn, before));
            compare(released, before);
        }
    }
}
