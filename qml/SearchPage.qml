import QtQuick
import dev.pxldi.prism

// Search: a field on top, results below as you type. Songs play as a queue
// of the song results; artists, albums and matching playlists open their
// pages.
Item {
    id: root

    property var library: []
    property color accent
    property int topInset: 0
    property int bottomInset: 0
    readonly property alias flickable: results
    signal openArtist(string id)
    signal openAlbum(string id)
    signal openPlaylist(string id)
    signal openGenre(string name)
    // The back and forward arrows; Main keeps the history.
    property bool canGoBack: false
    property bool canGoForward: false
    signal goBack
    signal goForward

    function setQuery(text) {
        field.text = text;
    }

    function focusField() {
        field.forceActiveFocus();
        field.selectAll();
    }

    readonly property string query: field.text.trim()
    // Results belong to the text typed; older ones are not shown.
    readonly property var found: {
        const f = JSON.parse(Backend.searchJson);
        return f && f.query === query ? f : null;
    }
    readonly property var playlists: query === "" ? []
        : library.filter(i => i.kind === "playlist" && i.name.toLowerCase().includes(query.toLowerCase()))
    readonly property string nowId: JSON.parse(Backend.nowJson)?.id ?? ""
    // Genre tiles for an empty field, loaded the first time search shows.
    readonly property var genres: JSON.parse(Backend.genresJson) ?? []
    onVisibleChanged: if (visible) Backend.loadGenres()

    NavArrows {
        id: arrows
        x: 24
        anchors.verticalCenter: box.verticalCenter
        canGoBack: root.canGoBack
        canGoForward: root.canGoForward
        onGoBack: root.goBack()
        onGoForward: root.goForward()
    }

    // The field.
    Rectangle {
        id: box
        x: arrows.x + arrows.width + 16
        y: root.topInset
        width: Math.min(560, root.width - x - 32)
        height: 48
        radius: 24
        color: Qt.rgba(1, 1, 1, field.activeFocus ? 0.14 : 0.09)
        border.width: 1
        border.color: field.activeFocus ? Qt.alpha(root.accent, 0.6) : Qt.rgba(1, 1, 1, 0.1)
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Behavior on border.color { ColorAnimation { duration: Theme.fast } }

        SvgIcon {
            id: lens
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            size: 20
            path: Icons.search
            color: Theme.textDim
        }
        TextInput {
            id: field
            anchors.left: lens.right
            anchors.leftMargin: 10
            anchors.right: clear.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            selectionColor: Qt.alpha(root.accent, 0.5)
            font.family: Theme.font
            font.pixelSize: 16
            clip: true
            onTextChanged: debounce.restart()
            Keys.onEscapePressed: text = ""
        }
        Text {
            anchors.left: field.left
            anchors.verticalCenter: parent.verticalCenter
            visible: field.text === ""
            text: qsTr("What do you want to listen to?")
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: 16
        }
        IconButton {
            id: clear
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32
            visible: field.text !== ""
            icon: Icons.close
            iconSize: 14
            onClicked: { field.text = ""; field.forceActiveFocus(); }
        }
    }

    // Waits until typing pauses, so not every key is a request.
    Timer {
        id: debounce
        interval: 250
        onTriggered: Backend.search(field.text)
    }

    Flickable {
        id: results
        anchors.top: box.bottom
        anchors.topMargin: 16
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: column.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        clip: true

        Column {
            id: column
            width: results.width
            spacing: 0

            Text {
                x: 32
                topPadding: 40
                visible: root.query !== "" && root.found !== null && root.found.songs.length === 0
                         && root.found.artists.length === 0 && root.found.albums.length === 0
                         && root.playlists.length === 0
                text: qsTr("Nothing found for “%1”.").arg(root.query)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 16
            }

            Text {
                x: 32
                topPadding: 8
                bottomPadding: 10
                visible: (root.found?.songs.length ?? 0) > 0
                text: qsTr("Songs")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.Bold
            }
            Repeater {
                model: root.found?.songs.slice(0, 8) ?? []
                Item {
                    id: slot
                    required property var modelData
                    required property int index
                    width: column.width
                    height: row.height
                    TrackRow {
                        id: row
                        x: 32
                        width: column.width - 64
                        track: slot.modelData
                        index: slot.index
                        accent: root.accent
                        wide: true
                        current: slot.modelData.id === root.nowId
                        playing: current && Backend.playing
                        onPlay: current ? Backend.togglePause() : Backend.playSearch(slot.index)
                    }
                }
            }

            Cards {
                x: 32; width: column.width - 64; topPadding: 28
                title: qsTr("Artists")
                kind: "artist"
                round: true
                items: (root.found?.artists ?? []).map(a => ({ id: a.id, name: a.name, coverId: a.coverId, sub: qsTr("Artist") }))
                onOpened: id => root.openArtist(id)
            }
            Cards {
                x: 32; width: column.width - 64; topPadding: 28
                title: qsTr("Albums")
                items: (root.found?.albums ?? []).map(a => ({ id: a.id, name: a.name, coverId: a.coverId,
                                                              sub: [a.year, a.artist].filter(x => x).join(" • ") }))
                onOpened: id => root.openAlbum(id)
            }
            Cards {
                x: 32; width: column.width - 64; topPadding: 28
                title: qsTr("Playlists")
                kind: "playlist"
                items: root.playlists.map(p => ({ id: p.id, name: p.name, coverId: p.coverId, sub: p.by }))
                onOpened: id => root.openPlaylist(id)
            }

            // An empty field browses by genre, like Spotify's "Browse all".
            Column {
                id: browse
                x: 32
                width: column.width - 64
                topPadding: 8
                spacing: 14
                visible: root.query === ""
                readonly property int columns: Math.max(2, Math.floor((width + 16) / (220 + 16)))
                readonly property real tileWidth: (width - (columns - 1) * 16) / columns

                Text {
                    text: qsTr("Browse all")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.weight: Font.Bold
                }
                Text {
                    visible: root.genres.length === 0
                    text: Backend.genresJson === "null" ? qsTr("Loading genres…") : qsTr("The server lists no genres.")
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 15
                }
                Flow {
                    width: parent.width
                    spacing: 16
                    Repeater {
                        model: browse.visible ? root.genres : []
                        GenreTile {
                            required property var modelData
                            width: browse.tileWidth
                            genre: modelData
                            onOpened: root.openGenre(modelData.name)
                        }
                    }
                }
            }

            Item { width: 1; height: root.bottomInset + 32 }
        }
    }

    Item {
        anchors.fill: results
        SmoothScroll { flickable: results }
    }
}
