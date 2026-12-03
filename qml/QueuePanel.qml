import QtQuick
import dev.pxldi.prism

// The play queue: the song playing and what comes next, in play order (so
// shuffled when shuffle is on). A click jumps there.
GlassPanel {
    id: root

    signal close

    readonly property var queue: JSON.parse(Backend.queueJson)
    readonly property int current: Backend.queueIndex
    readonly property var now: current >= 0 && current < queue.length ? queue[current] : null
    readonly property var next: current >= 0 ? queue.slice(current + 1) : queue

    Text {
        id: title
        x: 20; y: 18
        text: qsTr("Queue")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 18
        font.weight: Font.Bold
    }
    IconButton {
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: title.verticalCenter
        width: 32; height: 32
        icon: Icons.close
        iconSize: 16
        onClicked: root.close()
    }

    // The playing song stays on top; only what comes next scrolls.
    Column {
        id: head
        anchors.top: title.bottom
        anchors.topMargin: 12
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 2
        Section { text: qsTr("Now playing"); visible: root.now !== null }
        QueueRow {
            visible: root.now !== null
            width: parent.width
            entry: root.now
            queueIndex: root.current
            current: true
        }
        Section { text: qsTr("Next up"); visible: root.next.length > 0 }
    }

    ListView {
        id: list
        anchors.top: head.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 8
        anchors.topMargin: 2
        clip: true
        interactive: false
        reuseItems: true
        model: root.next
        spacing: 2

        delegate: QueueRow {
            required property var modelData
            required property int index
            width: ListView.view.width
            entry: modelData
            // Index in the whole queue.
            queueIndex: root.current + 1 + index
        }

        footer: Item {
            width: list.width
            height: 60
            Text {
                anchors.centerIn: parent
                visible: root.queue.length === 0
                text: qsTr("Nothing queued")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
            }
        }
    }

    Item {
        anchors.fill: list
        SmoothScroll { flickable: list; step: 90 }
    }

    component Section: Text {
        leftPadding: 12
        topPadding: 10
        bottomPadding: 6
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }

    component QueueRow: Item {
        id: row
        property var entry: null
        property int queueIndex: 0
        property bool current: false
        height: 56

        readonly property bool hovered: hover.hovered
        HoverHandler { id: hover; cursorShape: row.current ? Qt.ArrowCursor : Qt.PointingHandCursor }
        TapHandler { enabled: !row.current; onTapped: Backend.playQueueIndex(row.queueIndex) }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: point => Menus.open("song", { id: row.entry.id, name: row.entry.title, artistId: row.entry.artistId,
                                                    albumId: row.entry.albumId, starred: row.entry.starred },
                                          row, point.position.x, point.position.y)
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusSmall
            color: row.hovered && !row.current ? Theme.hover : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
        Image {
            id: thumb
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 40; height: 40
            source: {
                void Backend.coversVersion;
                return Backend.coverUrl(row.entry?.coverId ?? "", 80, 12);
            }
            sourceSize: Qt.size(80, 80)
            asynchronous: true
            mipmap: true
        }
        Column {
            anchors.left: thumb.right
            anchors.leftMargin: 12
            anchors.right: length.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
                width: parent.width
                text: row.entry?.title ?? ""
                color: row.current ? root.accent : Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: row.entry?.artist ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 13
                elide: Text.ElideRight
            }
        }
        Text {
            id: length
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: Icons.duration(row.entry?.duration ?? 0)
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: 13
            font.features: { "tnum": 1 }
        }
    }
}
