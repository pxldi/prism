import QtQuick
import dev.pxldi.prism

// A heading and a wrapping grid of cover cards (albums, artists). Covers are
// rounded on disk and fetched when the card first shows; artists are round.
Column {
    id: root

    property string title
    // [{ id, name, coverId, sub }]; `sub` is the line under the name.
    property var items: []
    property bool round: false
    // What the cards are, for the right-click menu.
    property string kind: "album"
    signal opened(string id)

    visible: items.length > 0
    spacing: 14

    Text {
        text: root.title
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 22
        font.weight: Font.Bold
    }

    Flow {
        width: parent.width
        spacing: 8
        Repeater {
            model: root.items
            Item {
                id: card
                required property var modelData
                width: 176
                height: 236
                readonly property bool hovered: hover.hovered
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.opened(card.modelData.id) }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: point => Menus.open(root.kind, card.modelData, card, point.position.x, point.position.y)
                }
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
                    source: {
                        void Backend.coversVersion;
                        return Backend.coverUrl(card.modelData.coverId ?? "", 320, root.round ? 160 : 16);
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
                    horizontalAlignment: root.round ? Text.AlignHCenter : Text.AlignLeft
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
                    horizontalAlignment: root.round ? Text.AlignHCenter : Text.AlignLeft
                    text: card.modelData.sub ?? ""
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }
        }
    }
}
