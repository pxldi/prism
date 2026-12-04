import QtQuick
import dev.pxldi.prism

// A thin track that grows on hover; the filled part takes the cover's
// accent. Used for progress and volume.
Item {
    id: slider

    property real value
    property color accent
    // Thickness of the track at rest; it grows by half on hover.
    property real thickness: 4
    signal moved(real value)
    signal released
    height: 16

    readonly property bool active: sliderMouse.containsMouse || sliderMouse.pressed

    Rectangle {
        id: groove
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: slider.active ? slider.thickness * 1.5 : slider.thickness
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.22)
        Behavior on height { NumberAnimation { duration: Theme.fast } }

        Rectangle {
            width: parent.width * slider.value
            height: parent.height
            radius: parent.radius
            color: slider.active ? slider.accent : Theme.text
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
    }
    Rectangle {
        x: groove.width * slider.value - width / 2
        anchors.verticalCenter: parent.verticalCenter
        width: slider.thickness * 3.25
        height: width
        radius: width / 2
        color: "white"
        scale: slider.active ? 1 : 0
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutBack } }
    }
    MouseArea {
        id: sliderMouse
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: m => slider.moved(Math.max(0, Math.min(1, m.x / width)))
        onReleased: slider.released()
        onPositionChanged: m => {
            if (pressed)
                slider.moved(Math.max(0, Math.min(1, m.x / width)));
        }
    }
}
