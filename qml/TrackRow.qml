import QtQuick

Item {
    id: root

    required property var track
    required property int index
    property color accent
    property bool current: false

    height: 56

    // HoverHandler stays active while the pointer is over a child button.
    readonly property bool hovered: hover.hovered

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusSmall
        color: mouse.pressed ? Theme.pressed : (root.hovered ? Theme.hover : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.fast } }
    }

    // Number column: turns into a play icon on hover.
    Item {
        id: numberCol
        x: 16
        width: 32
        height: parent.height

        Text {
            anchors.centerIn: parent
            text: root.track.track ?? (root.index + 1)
            color: root.current ? root.accent : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 15
            opacity: root.hovered ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        }
        IconButton {
            anchors.centerIn: parent
            width: 32; height: 32
            icon: Icons.play
            iconSize: 16
            color: Theme.text
            hoverBackground: "transparent"
            opacity: root.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        }
    }

    Column {
        anchors.left: numberCol.right
        anchors.leftMargin: 16
        anchors.right: format.left
        anchors.rightMargin: 24
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            width: parent.width
            text: root.track.title
            color: root.current ? root.accent : Theme.text
            font.family: Theme.font
            font.pixelSize: 16
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.track.artist
            color: root.hovered ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 14
            elide: Text.ElideRight
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
    }

    Text {
        id: format
        anchors.right: heart.left
        anchors.rightMargin: 24
        anchors.verticalCenter: parent.verticalCenter
        text: root.track.format ?? ""
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: 12
        font.letterSpacing: 0.6
        visible: root.parent && root.parent.width > 640
    }

    IconButton {
        id: heart
        anchors.right: durationText.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 32; height: 32
        icon: root.track.starred ? Icons.heart : Icons.heartOutline
        iconSize: 17
        color: root.track.starred ? root.accent : Theme.textDim
        hoverBackground: "transparent"
        opacity: root.track.starred || root.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }

    Text {
        id: durationText
        anchors.right: parent.right
        anchors.rightMargin: 24
        anchors.verticalCenter: parent.verticalCenter
        width: 44
        horizontalAlignment: Text.AlignRight
        text: Icons.duration(root.track.duration)
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: 14
        font.features: { "tnum": 1 }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        z: -1
    }
}
