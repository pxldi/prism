import QtQuick
import dev.pxldi.prism

// Home: a greeting, quick tiles for the newest library items, and shelves
// of albums, playlists and artists, one row each.
Item {
    id: root

    property var library: []
    property color accent
    property int topInset: 0
    property int bottomInset: 0
    readonly property alias flickable: list
    signal open(string kind, string id)
    // The back and forward arrows; Main keeps the history.
    property bool canGoBack: false
    property bool canGoForward: false
    signal goBack
    signal goForward

    readonly property var home: JSON.parse(Backend.homeJson)

    function greeting() {
        const h = new Date().getHours();
        return h < 5 ? qsTr("Good night") : h < 12 ? qsTr("Good morning")
             : h < 18 ? qsTr("Good afternoon") : qsTr("Good evening");
    }
    function cards(list, sub) {
        return (list ?? []).slice(0, 14).map(i => ({ id: i.id, name: i.name, coverId: i.coverId, sub: sub(i) }));
    }

    Flickable {
        id: list
        anchors.fill: parent
        contentHeight: column.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        clip: true

        Column {
            id: column
            width: list.width
            topPadding: root.topInset

            NavArrows {
                x: 24
                canGoBack: root.canGoBack
                canGoForward: root.canGoForward
                onGoBack: root.goBack()
                onGoForward: root.goForward()
            }

            Text {
                x: 32
                topPadding: 16
                bottomPadding: 18
                text: root.greeting()
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 32
                font.weight: Font.Black
                font.letterSpacing: -0.5
            }

            // Quick tiles: the newest things in the library.
            Grid {
                id: tiles
                x: 32
                width: column.width - 64
                columns: width > 900 ? 4 : 2
                spacing: 8
                readonly property real tileWidth: (width - spacing * (columns - 1)) / columns
                Repeater {
                    model: root.library.slice(0, 8)
                    Rectangle {
                        id: tile
                        required property var modelData
                        width: tiles.tileWidth
                        height: 64
                        radius: 8
                        color: hover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                        Behavior on color { ColorAnimation { duration: Theme.fast } }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: point => {
                                if (!tilePlay.hit(tile, point.position))
                                    root.open(tile.modelData.kind, tile.modelData.id);
                            }
                        }
                        PlayButton {
                            id: tilePlay
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 36; height: 36
                            round: true
                            shown: hover.hovered
                            kind: tile.modelData.kind
                            itemId: tile.modelData.id
                            z: 1
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: point => Menus.open(tile.modelData.kind, tile.modelData, tile,
                                                          point.position.x, point.position.y)
                        }
                        Image {
                            id: tileArt
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 48; height: 48
                            source: {
                                void Backend.coversVersion;
                                return Backend.coverUrl(tile.modelData.coverId ?? "", 96,
                                                        tile.modelData.kind === "artist" ? 48 : 12);
                            }
                            sourceSize: Qt.size(96, 96)
                            asynchronous: true
                            mipmap: true
                        }
                        Text {
                            anchors.left: tileArt.right
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            // Makes room for the play button on hover.
                            anchors.rightMargin: hover.hovered ? 60 : 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: tile.modelData.name
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            Cards {
                x: 32; width: column.width - 32; topPadding: 36; shelf: true
                title: qsTr("Recently played")
                items: root.cards(root.home?.recent, i => i.sub)
                onOpened: id => root.open("album", id)
            }
            Cards {
                x: 32; width: column.width - 32; topPadding: 36; shelf: true
                title: qsTr("Your playlists")
                kind: "playlist"
                items: root.cards(root.library.filter(i => i.kind === "playlist"), i => i.by)
                onOpened: id => root.open("playlist", id)
            }
            Cards {
                x: 32; width: column.width - 32; topPadding: 36; shelf: true
                title: qsTr("Recently added")
                items: root.cards(root.home?.newest, i => i.sub)
                onOpened: id => root.open("album", id)
            }
            Cards {
                x: 32; width: column.width - 32; topPadding: 36; shelf: true
                title: qsTr("Most played")
                items: root.cards(root.home?.frequent, i => i.sub)
                onOpened: id => root.open("album", id)
            }
            Cards {
                x: 32; width: column.width - 32; topPadding: 36; shelf: true
                title: qsTr("Artists you like")
                kind: "artist"
                round: true
                items: root.cards(root.library.filter(i => i.kind === "artist"), i => qsTr("Artist"))
                onOpened: id => root.open("artist", id)
            }

            Item { width: 1; height: root.bottomInset + 32 }
        }
    }

    Item {
        anchors.fill: list
        SmoothScroll { flickable: list }
    }
}
