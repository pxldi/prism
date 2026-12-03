import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// A round button with an SVG path icon drawn in a 24x24 box.
Item {
    id: root

    property string icon
    property real iconSize: 20
    property color color: Theme.textDim
    property color hoverColor: Theme.text
    property color background: "transparent"
    property color hoverBackground: Theme.hover
    property bool active: false
    property real hoverScale: 1.06
    // A soft shadow in this color under the button, for the main actions.
    property color glow: "transparent"
    signal clicked

    implicitWidth: 36
    implicitHeight: 36

    readonly property bool hovered: mouse.containsMouse

    RectangularShadow {
        anchors.fill: bg
        visible: root.glow.a > 0
        radius: width / 2
        offset.y: 6
        blur: 22
        spread: -2
        color: root.glow
        scale: bg.scale
        opacity: root.hovered ? 1 : 0.75
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: width / 2
        color: root.hovered ? root.hoverBackground : root.background
        scale: mouse.pressed ? 0.94 : (root.hovered ? root.hoverScale : 1.0)
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }

        Shape {
            anchors.centerIn: parent
            width: 24
            height: 24
            scale: root.iconSize / 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: root.active ? Theme.text : (root.hovered ? root.hoverColor : root.color)
                Behavior on fillColor { ColorAnimation { duration: Theme.fast } }
                PathSvg { path: root.icon }
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
