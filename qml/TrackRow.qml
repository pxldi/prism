import QtQuick
import dev.pxldi.prism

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
    // Merged into the item the right-click menu gets (the playlist and
    // place, so it can remove the song from there).
    property var menuExtra: ({})
    // Picked with a click; Ctrl and Shift add more (AlbumPage.pick).
    property bool selected: false
    // The ids of every picked song when this row is one of several: the
    // menu and a drag then act on all of them.
    property var group: []
    // Play this track, or pause/resume it when it is the current one.
    signal play
    signal select(int modifiers)

    height: 56

    // HoverHandler stays active while the pointer is over a child button.
    readonly property bool hovered: hover.hovered

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusSmall
        color: root.selected ? Qt.alpha(root.accent, root.hovered ? 0.24 : 0.18)
             : mouse.pressed ? Theme.pressed : (root.hovered ? Theme.hover : "transparent")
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
        // The current track shows level bars instead of its number. Made
        // only for that row: every object here is paid for each time a row
        // scrolls into view.
        Loader {
            anchors.centerIn: parent
            active: root.current
            opacity: root.hovered ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.fast } }
            sourceComponent: PlayingBars {
                playing: root.playing
                color: root.accent
            }
        }
        // The play button exists only while the row is hovered.
        Loader {
            anchors.centerIn: parent
            active: root.hovered
            sourceComponent: IconButton {
                width: 32; height: 32
                icon: root.playing ? Icons.pause : Icons.play
                iconSize: 16
                onClicked: root.play()
                color: Theme.text
                hoverBackground: "transparent"
            }
        }
    }

    // Liked rows only: the cover, already rounded on disk (covers.rs), so
    // the row needs no shader. Album rows do not build it at all.
    Loader {
        id: thumb
        anchors.left: numberCol.right
        anchors.leftMargin: root.wide ? 12 : 0
        anchors.verticalCenter: parent.verticalCenter
        width: root.wide ? 40 : 0
        height: 40
        active: root.wide
        sourceComponent: Image {
            // Fetched on demand; covers_version changes when it arrives.
            source: {
                void Backend.coversVersion;
                return Backend.coverUrl(root.track.coverId ?? "", 80, 12);
            }
            sourceSize: Qt.size(80, 80)
            asynchronous: true
            smooth: true
            mipmap: true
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
        ArtistLinks {
            width: Math.min(parent.width, implicitWidth)
            credit: root.track.artist ?? ""
            artistId: root.track.artistId ?? ""
            color: root.hovered ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 14
            elide: Text.ElideRight
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
    }

    LinkText {
        x: root.albumX
        width: Math.min(root.addedX - x - 24, implicitWidth)
        anchors.verticalCenter: parent.verticalCenter
        visible: root.showColumns
        enabled: !!root.track.albumId
        onActivated: Backend.openAlbum(root.track.albumId)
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
        visible: root.showColumns && !!root.track.added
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

    // Heart as an image icon: it is visible on every liked row, and a Shape
    // per row made scrolling into new rows drop frames.
    Item {
        id: heart
        anchors.right: durationText.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 32; height: 32
        readonly property bool liked: {
            const changes = JSON.parse(Backend.starChanges);
            return root.track.id in changes ? changes[root.track.id] : !!root.track.starred;
        }
        opacity: liked || root.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }

        SvgIcon {
            anchors.centerIn: parent
            size: 17
            path: heart.liked ? Icons.heart : Icons.heartOutline
            color: heart.liked ? (heartTap.hovered ? Qt.lighter(root.accent, 1.15) : root.accent)
                               : (heartTap.hovered ? Theme.text : Theme.textDim)
            scale: heartTap.pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: Theme.fast } }
        }
        HoverHandler { id: heartTap; cursorShape: Qt.PointingHandCursor
            readonly property bool pressed: heartPress.pressed }
        TapHandler { id: heartPress; onTapped: Backend.toggleStar(root.track.id) }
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
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        z: -1
        // Dragging the row carries the song to a playlist in the sidebar.
        preventStealing: true
        property point pressAt
        onPressed: ev => pressAt = Qt.point(ev.x, ev.y)
        onPositionChanged: ev => {
            if (!(ev.buttons & Qt.LeftButton))
                return;
            if (SongDrag.active)
                SongDrag.move(root, ev.x, ev.y);
            else if (Math.hypot(ev.x - pressAt.x, ev.y - pressAt.y) > 8)
                SongDrag.begin(root.group.length > 1
                               ? { ids: root.group, title: qsTr("%1 songs").arg(root.group.length), artist: "" }
                               : { id: root.track.id, title: root.track.title, artist: root.track.artist ?? "" },
                               root, ev.x, ev.y);
        }
        onReleased: SongDrag.end()
        onCanceled: SongDrag.cancel()
        onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) root.play(); }
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.select(mouse.modifiers);
            else if (root.group.length > 1)
                Menus.open("songs", { id: JSON.stringify(root.group), count: root.group.length,
                                      liked: root.menuExtra.groupLiked ?? false }, root, mouse.x, mouse.y);
            else if (mouse.button === Qt.RightButton)
                Menus.open("song", Object.assign({ id: root.track.id, name: root.track.title, artistId: root.track.artistId,
                                                   albumId: root.track.albumId, starred: root.track.starred },
                                                 root.menuExtra), root, mouse.x, mouse.y);
        }
    }
}
