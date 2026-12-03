import QtQuick
import dev.pxldi.prism

// Plays an album, playlist or artist straight from its cover, shown while
// the row or card under the pointer is hovered: a dark scrim with a play
// icon over a small cover, or a round accent button that rises in on a card.
Item {
    id: root

    property bool shown: false
    property string kind
    property string itemId
    property bool round: false
    // The scrim's corners, to match the cover under it.
    property real radius: 6
    readonly property bool hovered: area.containsMouse

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.fast } }
    transform: Translate {
        y: root.round && !root.shown ? 6 : 0
        Behavior on y { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }
    }

    Rectangle {
        visible: !root.round
        anchors.fill: parent
        radius: root.radius
        color: Qt.rgba(0, 0, 0, area.containsMouse ? 0.6 : 0.45)
    }
    Rectangle {
        visible: root.round
        anchors.fill: parent
        radius: width / 2
        color: area.containsMouse ? Qt.lighter(Backend.accent, 1.12) : Backend.accent
        scale: area.pressed ? 0.94 : (area.containsMouse ? 1.05 : 1)
        Behavior on scale { NumberAnimation { duration: Theme.fast } }
    }
    SvgIcon {
        anchors.centerIn: parent
        // The triangle's weight sits left of its box; nudged to look centred.
        anchors.horizontalCenterOffset: root.width * 0.03
        size: root.width * (root.round ? 0.46 : 0.5)
        path: Icons.play
        color: root.round ? "#0d0e14" : "white"
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Backend.playItem(root.kind, root.itemId)
    }

    // Whether a tap at `point` (in `from`'s coordinates) hit this button, so
    // the row or card under it does not open its page as well.
    function hit(from, point) {
        if (!shown)
            return false;
        const p = mapFromItem(from, point.x, point.y);
        return p.x >= 0 && p.y >= 0 && p.x <= width && p.y <= height;
    }
}
