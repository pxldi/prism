import QtQuick
import dev.pxldi.prism

// The play queue: the song playing and what comes next, in play order (so
// shuffled when shuffle is on). A click jumps there.
GlassPanel {
    id: root
    // Floats over the page: clicks and hover stay here.
    blocking: true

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
        id: closeButton
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: title.verticalCenter
        width: 32; height: 32
        icon: Icons.close
        iconSize: 16
        onClicked: root.close()
    }
    // The song playing and what comes next become a playlist, which opens.
    Text {
        anchors.right: closeButton.left
        anchors.rightMargin: 8
        anchors.verticalCenter: title.verticalCenter
        visible: root.now !== null
        text: qsTr("Save as playlist")
        color: saveHover.hovered ? Theme.text : Theme.textDim
        font.family: Theme.font
        font.pixelSize: 13
        font.weight: Font.DemiBold
        HoverHandler { id: saveHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            onTapped: Backend.createPlaylist(qsTr("Queue, %1").arg(Qt.formatDate(new Date(), "d MMM yyyy")), "queue", "")
        }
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
        Item {
            width: parent.width
            height: nextLabel.height
            visible: root.next.length > 0
            // Only Autoplay's songs left: the heading says so itself.
            Section { id: nextLabel; text: root.group(root.next[0]) }
            Text {
                id: clear
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.bottom: nextLabel.bottom
                anchors.bottomMargin: 6
                text: qsTr("Clear")
                color: clearHover.hovered ? Theme.text : Theme.textDim
                font.family: Theme.font
                font.pixelSize: 13
                font.weight: Font.DemiBold
                HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Backend.clearQueue() }
            }
        }
    }

    // What comes next falls into groups, each with its heading: songs you
    // queued by hand, then the rest of what you played, then Autoplay.
    function group(entry) {
        return !entry ? "" : entry.byHand ? qsTr("Next in queue")
             : entry.autoplay ? qsTr("Autoplay") : qsTr("Next up");
    }

    // Dragging a coming song: where it would land, as a slot between rows
    // (0 = before the first), or -1.
    property int dropSlot: -1
    // Rows differ in height (the Autoplay heading sits in one), so the slot
    // comes from the row under the pointer: its upper half means before it.
    function slotAt(sceneY) {
        const y = list.mapFromItem(null, 0, sceneY).y + list.contentY;
        const i = list.indexAt(20, y);
        if (i < 0)
            return y < list.originY + 1 ? 0 : root.next.length;
        const item = list.itemAtIndex(i);
        return y - item.y < item.head + 28 ? i : i + 1;
    }
    function slotY(slot) {
        if (slot < root.next.length) {
            const item = list.itemAtIndex(slot);
            return item ? item.y + item.head : list.originY;
        }
        const last = list.itemAtIndex(root.next.length - 1);
        return last ? last.y + last.height : list.originY;
    }
    function drop(from, slot) {
        const fromLocal = from - root.current - 1;
        const toLocal = slot > fromLocal ? slot - 1 : slot;
        if (toLocal !== fromLocal)
            Backend.moveInQueue(from, root.current + 1 + toLocal);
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
            // The first song Autoplay added carries its heading.
            heading: index > 0 && root.group(modelData) !== root.group(root.next[index - 1]) ? root.group(modelData) : ""
        }

        // The drop line.
        Rectangle {
            visible: root.dropSlot >= 0
            parent: list.contentItem
            x: 8
            width: list.width - 16
            height: 2
            radius: 1
            color: root.accent
            y: root.dropSlot >= 0 ? root.slotY(root.dropSlot) - 2 : 0
            z: 10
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
        property string heading
        readonly property real head: heading !== "" ? 34 : 0
        height: 56 + head

        Section {
            visible: row.heading !== ""
            text: row.heading
        }

        readonly property bool hovered: hover.hovered
        HoverHandler { id: hover; cursorShape: row.current ? Qt.ArrowCursor : Qt.PointingHandCursor }
        TapHandler { enabled: !row.current; onTapped: Backend.playQueueIndex(row.queueIndex) }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: point => Menus.open("song", { id: row.entry.id, name: row.entry.title, artistId: row.entry.artistId,
                                                    albumId: row.entry.albumId, starred: row.entry.starred,
                                                    queueIndex: row.current ? -1 : row.queueIndex },
                                          row, point.position.x, point.position.y)
        }
        // Drag a coming song to another place in the queue.
        DragHandler {
            id: drag
            enabled: !row.current
            target: null
            yAxis.enabled: true
            xAxis.enabled: false
            onCentroidChanged: if (active) root.dropSlot = root.slotAt(centroid.scenePosition.y)
            onActiveChanged: {
                if (active) {
                    root.dropSlot = root.slotAt(centroid.scenePosition.y);
                } else {
                    if (root.dropSlot >= 0)
                        root.drop(row.queueIndex, root.dropSlot);
                    root.dropSlot = -1;
                }
            }
        }
        opacity: drag.active ? 0.4 : 1

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: row.head
            radius: Theme.radiusSmall
            color: row.hovered && !row.current ? Theme.hover : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
        Image {
            id: thumb
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: row.head / 2
            width: 40; height: 40
            source: {
                void Backend.coversVersion;
                return Backend.coverUrl(row.entry?.coverId ?? "", 80, 12);
            }
            sourceSize: Qt.size(80, 80)
            asynchronous: true
            mipmap: true
        }
        // The playing track's cover carries the level bars, as in the rows
        // on the pages. Only that row builds them.
        Loader {
            anchors.fill: thumb
            active: row.current
            sourceComponent: Rectangle {
                radius: 4
                color: Qt.rgba(0, 0, 0, 0.45)
                PlayingBars {
                    anchors.centerIn: parent
                    playing: Backend.playing
                    color: "white"
                }
            }
        }
        Column {
            anchors.left: thumb.right
            anchors.leftMargin: 12
            anchors.right: length.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: row.head / 2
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
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: row.head / 2
            width: 32; height: 32
            visible: row.hovered && !row.current
            icon: Icons.close
            iconSize: 14
            onClicked: Backend.removeFromQueue(row.queueIndex)
        }
        Text {
            id: length
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: row.head / 2
            visible: !(row.hovered && !row.current)
            text: Icons.duration(row.entry?.duration ?? 0)
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: 13
            font.features: { "tnum": 1 }
        }
    }
}
