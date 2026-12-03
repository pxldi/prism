import QtQuick
import QtQuick.Effects

Item {
    id: root

    required property var track
    required property int index
    property color accent
    property bool current: false
    property bool playing: false
    // Liked songs: every row comes from another album, so it shows the
    // cover, the album and when the song was liked.
    property bool wide: false
    readonly property bool showColumns: wide && width > 760
    // Shared with the column header in AlbumPage.
    readonly property real albumX: Math.round(width * 0.42)
    readonly property real addedX: width - 132 - 120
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

    Item {
        id: thumb
        anchors.left: numberCol.right
        anchors.leftMargin: root.wide ? 12 : 0
        anchors.verticalCenter: parent.verticalCenter
        width: root.wide ? 40 : 0
        height: 40
        visible: root.wide
        Rectangle {
            anchors.fill: parent
            radius: 6
            color: Qt.rgba(1, 1, 1, 0.08)
        }
        Image {
            id: thumbImage
            anchors.fill: parent
            source: root.wide ? (root.track.cover ?? "") : ""
            sourceSize: Qt.size(80, 80)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        Rectangle {
            id: thumbMask
            anchors.fill: parent
            radius: 6
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            anchors.fill: parent
            visible: root.wide
            source: thumbImage
            maskEnabled: true
            maskSource: thumbMask
        }
    }

    Column {
        anchors.left: thumb.right
        anchors.leftMargin: root.wide ? 12 : 16
        anchors.right: root.showColumns ? undefined : format.left
        anchors.rightMargin: 24
        width: root.showColumns ? root.albumX - x - 24 : undefined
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
        x: root.albumX
        width: root.addedX - x - 24
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showColumns
        text: root.track.album ?? ""
        color: root.hovered ? Theme.text : Theme.textDim
        font.family: Theme.font
        font.pixelSize: 14
        elide: Text.ElideRight
    }

    Text {
        x: root.addedX
        width: 120
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showColumns
        text: Icons.relativeDate(root.track.added)
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: 14
    }

    // Audio format as a small outlined badge.
    Rectangle {
        id: format
        anchors.right: heart.left
        anchors.rightMargin: 24
        anchors.verticalCenter: parent.verticalCenter
        width: root.wide ? 0 : formatText.implicitWidth + 12
        height: 18
        radius: 5
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, root.hovered ? 0.28 : 0.16)
        visible: !root.wide && formatText.text !== "" && root.width > 560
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
