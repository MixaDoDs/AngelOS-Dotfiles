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
        onDismissMenu: menuOpen = false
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

        function test_rightHeldBlocksDrag() {
            mousePress(selection, 60, 55, Qt.RightButton);
            mousePress(selection, 80, 70, Qt.LeftButton);
            mouseMove(selection, 45, 70);
            mouseRelease(selection, 45, 70, Qt.RightButton);
            mouseMove(selection, 120, 70);
            mouseRelease(selection, 120, 70, Qt.LeftButton);
            compare(changed.count, 0);
            compare(cleared.count, 0);
        }

        function test_rightPressCancelsDrag() {
            mousePress(selection, 60, 55, Qt.LeftButton);
            mouseMove(selection, 90, 75);
            const started = selection.active;
            mousePress(selection, 90, 75, Qt.RightButton);
            const cancelled = !selection.active;
            const updates = changed.count;
            mouseRelease(selection, 90, 75, Qt.RightButton);
            mouseMove(selection, 120, 85);
            mouseRelease(selection, 120, 85, Qt.LeftButton);
            verify(started);
            verify(cancelled);
            compare(changed.count, updates);
        }

        function test_openMenuConsumesFirstLeftPress() {
            selection.menuOpen = true;
            mousePress(selection, 0, 8);
            const dismissedOnPress = !selection.menuOpen;
            mouseMove(selection, 120, 80);
            mouseRelease(selection, 120, 80);
            selection.menuOpen = false;
            verify(dismissedOnPress);
            compare(changed.count, 0);

            mousePress(selection, 80, 60);
            mouseMove(selection, 120, 80);
            mouseRelease(selection, 120, 80);
            compare(changed.signalArguments[0][0], Qt.rect(80, 60, 40, 20));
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
