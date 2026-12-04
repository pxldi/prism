import QtQuick
import QtQuick.Effects
import dev.pxldi.prism

// A genre on the search page: a tile in the colors of one of its albums,
// with that album's cover tilted into the corner.
Item {
    id: root

    // { name, albums, songs, coverId, color }
    property var genre
    signal opened

    height: Math.round(width * 0.56)

    readonly property color base: Theme.genreColor(genre.color ?? "#808080", genre.name)

    readonly property bool hovered: hover.hovered
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        onTapped: point => {
            if (!play.hit(root, point.position))
                root.opened();
        }
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: point => Menus.open("genre", { id: root.genre.name, name: root.genre.name },
                                      root, point.position.x, point.position.y)
    }

    Rectangle {
        id: tile
        anchors.fill: parent
        radius: 10
        color: root.hovered ? Qt.lighter(root.base, 1.12) : root.base
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: tileMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Image {
            readonly property real size: Math.round(root.height * 0.62)
            width: size; height: size
            x: root.width - size * 0.78
            y: root.height - size * 0.86
            rotation: 25
            scale: root.hovered ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic } }
            source: {
                void Backend.coversVersion;
                return Backend.coverUrl(root.genre.coverId ?? "", 256, 6);
            }
            sourceSize: Qt.size(256, 256)
            asynchronous: true
            mipmap: true
            smooth: true
            antialiasing: true
        }
    }

    Item {
        id: tileMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: 10 }
    }

    Text {
        x: 16; y: 14
        width: root.width * 0.62
        text: root.genre.name
        color: "white"
        font.family: Theme.font
        font.pixelSize: 20
        font.weight: Font.Black
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    Text {
        x: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        text: qsTr("%n albums", "", root.genre.albums ?? 0)
        color: Qt.rgba(1, 1, 1, 0.7)
        font.family: Theme.font
        font.pixelSize: 13
        opacity: root.hovered ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    }
    PlayButton {
        id: play
        x: 12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        width: 40; height: 40
        round: true
        shown: root.hovered
        kind: "genre"
        itemId: root.genre.name
    }
}
