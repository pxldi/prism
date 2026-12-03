import QtQuick
import dev.pxldi.prism

// The song playing, large: its cover, title, artists and album, and a
// little about the artist. The backdrop takes the cover's colors (Main).
Item {
    id: root

    property int topInset: 0
    property int bottomInset: 0
    property color accent
    readonly property alias flickable: list
    property bool canGoBack: false
    property bool canGoForward: false
    signal goBack
    signal goForward

    readonly property var now: JSON.parse(Backend.nowJson)
    readonly property var bio: JSON.parse(Backend.nowBio)
    onVisibleChanged: if (visible) Backend.fetchNowBio()
    onNowChanged: if (visible) Backend.fetchNowBio()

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
            spacing: 0

            NavArrows {
                x: 24
                canGoBack: root.canGoBack
                canGoForward: root.canGoForward
                onGoBack: root.goBack()
                onGoForward: root.goForward()
            }

            Text {
                x: 48
                topPadding: 60
                visible: !root.now
                text: qsTr("Play something to see it here.")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 26
                font.weight: Font.Bold
            }

            Item {
                visible: !!root.now
                width: column.width
                height: Math.min(column.width - 96, list.height * 0.58, 560) + 40
                Image {
                    id: art
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 24
                    width: Math.min(column.width - 96, list.height * 0.58, 560)
                    height: width
                    source: {
                        void Backend.coversVersion;
                        return Backend.coverUrl(root.now?.coverId ?? "", 600, 18);
                    }
                    sourceSize: Qt.size(600, 600)
                    asynchronous: true
                    mipmap: true
                }
            }

            Text {
                visible: !!root.now
                x: 48
                width: column.width - 96
                topPadding: 20
                horizontalAlignment: Text.AlignHCenter
                text: root.now?.title ?? ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 36
                font.weight: Font.Black
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Item {
                visible: !!root.now
                width: column.width
                height: artists.height + 6
                ArtistLinks {
                    id: artists
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, column.width - 96)
                    topPadding: 6
                    credit: root.now?.artist ?? ""
                    artistId: root.now?.artistId ?? ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 18
                    font.weight: Font.Medium
                }
            }
            Item {
                visible: !!root.now
                width: column.width
                height: album.height
                LinkText {
                    id: album
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, column.width - 96)
                    topPadding: 4
                    text: root.now?.album ?? ""
                    enabled: !!root.now?.albumId
                    onActivated: Backend.openAlbum(root.now.albumId)
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 15
                    elide: Text.ElideRight
                }
            }

            // About the artist, when the server knows something.
            Text {
                visible: (root.bio?.bio ?? "") !== ""
                x: 48
                topPadding: 40
                bottomPadding: 10
                text: qsTr("About the artist")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 20
                font.weight: Font.Bold
            }
            Text {
                visible: (root.bio?.bio ?? "") !== ""
                x: 48
                width: Math.min(column.width - 96, 760)
                text: root.bio?.bio ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 15
                lineHeight: 1.25
                wrapMode: Text.WordWrap
                maximumLineCount: 10
                elide: Text.ElideRight
            }

            Item { width: 1; height: root.bottomInset + 40 }
        }
    }

    Item {
        anchors.fill: list
        SmoothScroll { flickable: list }
    }
}
