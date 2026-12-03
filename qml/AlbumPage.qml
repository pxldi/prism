import QtQuick
import dev.pxldi.prism
import QtQuick.Effects

// Album header and track list. Lives inside the scrolling Flickable in Main.
Column {
    id: root

    property var album: null
    property color accent
    property int bottomInset: 0
    // The big play button hands over to the top bar's button: Main shrinks
    // it while it nears the bar and hides it once the bar has taken over.
    property real playScale: 1
    property real playOpacity: 1
    readonly property real playCenterY: header.height + actions.height / 2
    readonly property real playSize: 58
    readonly property bool coverReady: cover.status === Image.Ready
    // Playback state of this album, for the play button and the track list.
    readonly property bool queued: album !== null && Backend.queueAlbumId === album.id
    readonly property string nowId: JSON.parse(Backend.nowJson)?.id ?? ""

    spacing: 0

    // Header: cover, title, meta line.
    Item {
        id: header
        width: root.width
        height: 360

        Row {
            x: 24
            y: 20
            spacing: 8
            IconButton {
                icon: Icons.back
                iconSize: 22
                color: Theme.text
                background: Qt.rgba(0, 0, 0, 0.28)
                hoverBackground: Qt.rgba(0, 0, 0, 0.45)
            }
            IconButton {
                icon: Icons.forward
                iconSize: 22
                color: Theme.textDim
                background: Qt.rgba(0, 0, 0, 0.28)
                hoverBackground: Qt.rgba(0, 0, 0, 0.45)
            }
        }

        Item {
            id: coverBox
            x: 32
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            width: 232
            height: 232

            // Tight, so it stays inside the page's clip on the left.
            RectangularShadow {
                anchors.fill: cover
                offset.y: 12
                blur: 28
                spread: -6
                radius: 12
                color: Qt.rgba(0, 0, 0, 0.5)
            }

            Image {
                id: cover
                anchors.fill: parent
                source: root.album?.cover ?? ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(464, 464)
                asynchronous: true
                visible: false
            }
            Rectangle {
                id: coverMask
                anchors.fill: parent
                radius: 12
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                anchors.fill: parent
                source: cover
                maskEnabled: true
                maskSource: coverMask
                opacity: cover.status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.medium } }
            }
        }

        Column {
            anchors.left: coverBox.right
            anchors.leftMargin: 28
            anchors.right: parent.right
            anchors.rightMargin: 32
            anchors.bottom: coverBox.bottom
            spacing: 10

            Text {
                text: qsTr("Album")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            Text {
                id: title
                width: parent.width
                text: root.album?.name ?? ""
                color: Theme.text
                font.family: Theme.font
                font.weight: Font.Black
                font.letterSpacing: -1.5
                font.pixelSize: text.length > 34 ? 40 : (text.length > 18 ? 56 : 80)
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 32
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                elide: Text.ElideRight
                lineHeight: 0.95
            }
            Row {
                spacing: 6
                topPadding: 6
                Text {
                    text: root.album?.artist ?? ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
                Text {
                    readonly property var a: root.album
                    text: a ? [a.year, qsTr("%n songs", "", a.tracks.length), Icons.longDuration(a.duration)]
                              .filter(x => x).map(x => "• " + x).join("  ") : ""
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }
        }
    }

    // Action row.
    Item {
        id: actions
        width: root.width
        height: 96

        Row {
            x: 32
            anchors.verticalCenter: parent.verticalCenter
            spacing: 22

            IconButton {
                width: root.playSize; height: root.playSize
                scale: root.playScale
                opacity: root.playOpacity
                icon: root.queued && Backend.playing ? Icons.pause : Icons.play
                onClicked: root.queued ? Backend.togglePause() : Backend.playAlbum(0)
                iconSize: 26
                color: "#0b0b10"
                hoverColor: "#0b0b10"
                background: root.accent
                hoverBackground: Qt.lighter(root.accent, 1.12)
                hoverScale: 1.07
                Behavior on background { ColorAnimation { duration: Theme.slow } }
            }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.shuffle; iconSize: 26; width: 44; height: 44; hoverBackground: "transparent" }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.heartOutline; iconSize: 26; width: 44; height: 44; hoverBackground: "transparent" }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.more; iconSize: 26; width: 44; height: 44; hoverBackground: "transparent" }
        }
    }

    // Column header.
    Item {
        width: root.width
        height: 40

        Item {
            anchors.fill: parent
            anchors.leftMargin: 32
            anchors.rightMargin: 32

            Text {
                x: 16; width: 32
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "#"
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
            }
            Text {
                x: 64
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Title")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
            }
            IconButton {
                anchors.right: parent.right
                anchors.rightMargin: 28
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28
                icon: Icons.clock
                iconSize: 17
                hoverBackground: "transparent"
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Qt.rgba(1, 1, 1, 0.1)
            }
        }
    }

    Item { width: 1; height: 10 }

    Repeater {
        model: root.album?.tracks ?? []
        TrackRow {
            required property var modelData
            x: 32
            width: root.width - 64
            track: modelData
            accent: root.accent
            current: root.queued && modelData.id === root.nowId
            playing: current && Backend.playing
            onPlay: current ? Backend.togglePause() : Backend.playAlbum(index)
        }
    }

    Item { width: 1; height: root.bottomInset + 32 }
}
