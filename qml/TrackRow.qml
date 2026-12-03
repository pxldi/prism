import QtQuick

Item {
    id: root

    required property var track
    required property int index
    property color accent
    property bool current: false
    property bool playing: false
    // Play this track, or pause/resume it when it is the current one.
    signal play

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
            visible: !root.current
            text: root.track.track ?? (root.index + 1)
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: 15
            font.features: { "tnum": 1 }
            opacity: root.hovered ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        }
        // The current track shows level bars instead of its number.
        Row {
            anchors.centerIn: parent
            visible: root.current
            spacing: 2
            opacity: root.hovered ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
            Repeater {
                model: [0.55, 1.0, 0.75]
                Rectangle {
                    required property real modelData
                    anchors.bottom: parent.bottom
                    width: 3
                    height: 14 * modelData
                    radius: 1.5
                    color: root.accent
                }
            }
        }
        IconButton {
            anchors.centerIn: parent
            width: 32; height: 32
            icon: root.playing ? Icons.pause : Icons.play
            iconSize: 16
            onClicked: root.play()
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

    // Audio format as a small outlined badge.
    Rectangle {
        id: format
        anchors.right: heart.left
        anchors.rightMargin: 24
        anchors.verticalCenter: parent.verticalCenter
        width: formatText.implicitWidth + 12
        height: 18
        radius: 5
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, root.hovered ? 0.28 : 0.16)
        visible: formatText.text !== "" && root.width > 560
        Behavior on border.color { ColorAnimation { duration: Theme.fast } }
        Text {
            id: formatText
            anchors.centerIn: parent
            text: root.track.format ?? ""
            color: root.hovered ? Theme.textDim : Theme.textFaint
            font.family: Theme.font
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 0.8
        }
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
        onDoubleClicked: root.play()
    }
}
