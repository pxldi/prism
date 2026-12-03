import QtQuick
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
    // On/off buttons (shuffle, repeat, queue): colored and marked with a
    // dot while on.
    property bool active: false
    property color activeColor: Theme.text
    property bool showDot: false
    property real hoverScale: 1.06
    signal clicked

    implicitWidth: 36
    implicitHeight: 36

    readonly property bool hovered: mouse.containsMouse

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
                fillColor: root.active ? root.activeColor : (root.hovered ? root.hoverColor : root.color)
                Behavior on fillColor { ColorAnimation { duration: Theme.fast } }
                PathSvg { path: root.icon }
            }
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: -3
        width: 4; height: 4; radius: 2
        color: root.activeColor
        visible: root.showDot
        opacity: root.active ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
