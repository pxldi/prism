import QtQuick
import QtQuick.Effects
import dev.pxldi.prism

// A page of songs: an album, or the liked songs. A ListView, so only the
// rows on screen exist; the header (cover, title, play button, column
// titles) is the list's header item.
//
// ListView puts its header above y = 0, so the content starts at `originY`.
// `scrollY` is the offset from the top of the page, which is what the rest
// of the window works with.
ListView {
    id: root

    property var album: null
    property color accent
    property int bottomInset: 0
    // The big play button hands over to the top bar's button: Main shrinks
    // it while it nears the bar and hides it once the bar has taken over.
    property real playScale: 1
    property real playOpacity: 1
    readonly property real headerHeight: 360
    readonly property real actionsHeight: 96
    readonly property real playCenterY: headerHeight + actionsHeight / 2
    readonly property real playSize: 58
    readonly property bool liked: album?.kind === "liked"
    // Songs from different albums (liked songs, a playlist): rows show
    // cover and album.
    readonly property bool artist: album?.kind === "artist"
    readonly property bool mixed: liked || artist || album?.kind === "playlist"
    readonly property bool coverReady: liked || (headerItem?.coverReady ?? false)
    // Playback state of this page, for the play button and the rows.
    readonly property bool queued: album !== null && Backend.queueSource === album.id
    readonly property string nowId: JSON.parse(Backend.nowJson)?.id ?? ""

    readonly property real scrollY: contentY - originY
    readonly property real maxScrollY: Math.max(0, contentHeight - height)
    function scrollTo(y) {
        contentY = originY + Math.max(0, Math.min(maxScrollY, y));
    }

    model: album?.tracks ?? []
    cacheBuffer: 600
    reuseItems: true

    header: Item {
        id: head
        width: root.width
        height: root.headerHeight + root.actionsHeight + 50
        readonly property bool coverReady: cover.ready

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
            y: root.headerHeight - 28 - height
            width: 232
            height: 232

            // Tight, so it stays inside the page's clip on the left; the
            // same shape as the cover (a circle for artists).
            RectangularShadow {
                anchors.fill: parent
                offset.y: 12
                blur: 28
                spread: -6
                radius: root.artist ? width / 2 : 12
                color: Qt.rgba(0, 0, 0, 0.5)
            }

            RoundImage {
                id: cover
                anchors.fill: parent
                visible: !root.liked
                radius: root.artist ? width / 2 : 12
                // Small cached cover first, the 1000 px one once it is there.
                source: root.liked ? "" : Backend.pageCover
            }

            // Liked songs: a tile in the page's colors with a heart.
            Rectangle {
                anchors.fill: parent
                visible: root.liked
                radius: 12
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.lighter(root.accent, 1.05) }
                    GradientStop { position: 1.0; color: Qt.darker(root.accent, 1.9) }
                }
                IconButton {
                    anchors.centerIn: parent
                    width: 120; height: 120
                    icon: Icons.heart
                    iconSize: 84
                    color: "white"
                    hoverColor: "white"
                    hoverBackground: "transparent"
                    hoverScale: 1
                    enabled: false
                }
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
                text: root.artist ? qsTr("Artist") : (root.mixed ? qsTr("Playlist") : qsTr("Album"))
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            Text {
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
                LinkText {
                    visible: !root.artist
                    text: root.liked ? qsTr("Your favorites")
                        : (root.album?.kind === "playlist" ? (root.album?.owner ?? "") : (root.album?.artist ?? ""))
                    // An album's artist leads to the artist page.
                    enabled: root.album?.kind === "album" && !!root.album?.artistId
                    onActivated: Backend.openArtist(root.album.artistId)
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
                Text {
                    readonly property var a: root.album
                    text: !a ? "" : root.artist ? qsTr("%n releases", "", a.releaseCount ?? 0)
                        : [a.year, qsTr("%n songs", "", a.tracks.length), Icons.longDuration(a.duration)]
                              .filter(x => x).map(x => "• " + x).join("  ")
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }
        }

        // Action row.
        Row {
            x: 32
            y: root.headerHeight + (root.actionsHeight - root.playSize) / 2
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
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.shuffle; iconSize: 26; width: 44; height: 44
                hoverBackground: "transparent"
                active: Backend.shuffle
                activeColor: root.accent
                showDot: true
                onClicked: Backend.toggleShuffle()
            }
            // Likes the album or artist, which adds it to the library.
            IconButton {
                readonly property bool liked: {
                    const id = root.album?.id ?? "";
                    const changes = JSON.parse(Backend.starChanges);
                    return id in changes ? changes[id] : !!root.album?.starred;
                }
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.mixed || root.artist
                icon: liked ? Icons.heart : Icons.heartOutline
                iconSize: 26; width: 44; height: 44
                color: liked ? root.accent : Theme.textDim
                hoverColor: liked ? Qt.lighter(root.accent, 1.15) : Theme.text
                hoverBackground: "transparent"
                onClicked: Backend.togglePageStar()
            }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.more; iconSize: 26; width: 44; height: 44; hoverBackground: "transparent" }
        }

        // Artists: a "Popular" heading instead of column titles.
        Text {
            x: 32
            y: root.headerHeight + root.actionsHeight + 4
            visible: root.artist
            text: qsTr("Popular")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 22
            font.weight: Font.Bold
        }

        // Column titles, at the same x as the row columns (TrackRow).
        Item {
            id: columns
            visible: !root.artist
            x: 32
            y: root.headerHeight + root.actionsHeight
            width: root.width - 64
            height: 40
            readonly property bool wide: root.mixed && width > 760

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
                x: root.mixed ? 112 : 64
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Title")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
            }
            Text {
                x: Math.round(columns.width * 0.42)
                anchors.verticalCenter: parent.verticalCenter
                visible: columns.wide
                text: qsTr("Album")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
            }
            Text {
                x: columns.width - 132 - 120
                anchors.verticalCenter: parent.verticalCenter
                visible: columns.wide && root.liked
                text: qsTr("Date added")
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

    // ListView sets each delegate's x itself, so the row's indent lives in
    // a full-width wrapper.
    delegate: Item {
        id: slot
        required property var modelData
        required property int index
        width: root.width
        height: row.height

        TrackRow {
            id: row
            x: 32
            width: root.width - 64
            track: slot.modelData
            index: slot.index
            accent: root.accent
            wide: root.mixed
            current: root.queued && slot.modelData.id === root.nowId
            playing: current && Backend.playing
            onPlay: current ? Backend.togglePause() : Backend.playAlbum(slot.index)
        }
    }

    // Artists: the discography and the biography below the popular songs.
    footer: Column {
        width: root.width
        spacing: 0

        Releases { title: qsTr("Albums"); releases: root.artist ? (root.album?.albums ?? []) : [] }
        Releases { title: qsTr("Singles and EPs"); releases: root.artist ? (root.album?.singles ?? []) : [] }

        Column {
            visible: root.artist && !!root.album?.bio
            x: 32
            width: root.width - 64
            topPadding: 28
            spacing: 12
            Text {
                text: qsTr("About")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.Bold
            }
            Text {
                width: parent.width
                text: root.album?.bio ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 15
                lineHeight: 1.3
                wrapMode: Text.WordWrap
                maximumLineCount: 6
                elide: Text.ElideRight
            }
        }

        Item { width: 1; height: root.bottomInset + 32 }
    }

    // A row of release cards with a heading; a card opens its album.
    component Releases: Column {
        id: section
        property string title
        property var releases: []
        visible: releases.length > 0
        x: 32
        width: root.width - 64
        topPadding: 28
        spacing: 14

        Text {
            text: section.title
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 22
            font.weight: Font.Bold
        }
        Flow {
            width: parent.width
            spacing: 8
            Repeater {
                model: section.releases
                Item {
                    id: card
                    required property var modelData
                    width: 176
                    height: 236
                    readonly property bool hovered: cardHover.hovered
                    HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Backend.openAlbum(card.modelData.id) }
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: card.hovered ? Theme.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.fast } }
                    }
                    Image {
                        id: art
                        x: 8; y: 8
                        width: 160; height: 160
                        // Rounded on disk at twice the size, fetched on demand.
                        source: {
                            void Backend.coversVersion;
                            return Backend.coverUrl(card.modelData.coverId ?? "", 320, 16);
                        }
                        sourceSize: Qt.size(320, 320)
                        asynchronous: true
                        mipmap: true
                    }
                    Text {
                        x: 8
                        anchors.top: art.bottom
                        anchors.topMargin: 10
                        width: 160
                        text: card.modelData.name
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        x: 8
                        anchors.top: art.bottom
                        anchors.topMargin: 32
                        width: 160
                        text: [card.modelData.year, card.modelData.type].filter(x => x).join(" • ")
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
