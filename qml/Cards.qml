import QtQuick
import QtQuick.Effects
import dev.pxldi.prism

// A heading and a wrapping grid of cover cards (albums, artists). Covers are
// rounded on disk and fetched when the card first shows; artists are round.
// As a shelf (Home) the cards stay in one row that runs to the edge and
// fades out there, so resizing shows more or less of them instead of
// adding and dropping whole cards.
Column {
    id: root

    property string title
    // [{ id, name, coverId, sub }]; `sub` is the line under the name.
    property var items: []
    property bool round: false
    property bool shelf: false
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

    Item {
        id: strip
        width: parent.width
        height: flow.height
        clip: root.shelf
        // The fade only when the row is wider than the space.
        layer.enabled: root.shelf && flow.width > width
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fadeMask
            // Mask alpha maps to output alpha smoothly (see Main.qml).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

    Flow {
        id: flow
        // A shelf never wraps: it is as wide as all its cards.
        width: root.shelf ? root.items.length * 184 - 8 : strip.width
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
                TapHandler {
                    onTapped: point => {
                        if (!cardPlay.hit(card, point.position))
                            root.opened(card.modelData.id);
                    }
                }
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
                PlayButton {
                    id: cardPlay
                    x: art.x + art.width - width - 8
                    y: art.y + art.height - height - 8
                    width: 46; height: 46
                    round: true
                    shown: card.hovered
                    kind: root.kind
                    itemId: card.modelData.id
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

    Item {
        id: fadeMask
        width: strip.width
        height: strip.height
        visible: false
        layer.enabled: root.shelf
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "white" }
                GradientStop { position: Math.max(0, 1 - 96 / Math.max(1, fadeMask.width)); color: "white" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }
}
