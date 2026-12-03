import QtQuick

// A thin overlay scrollbar: shows while the page moves or the pointer is
// near it, then fades out. Dragging the thumb scrolls.
Item {
    id: root

    required property Flickable flickable
    property color accent: "white"

    width: 12
    readonly property real ratio: Math.min(1, flickable.height / Math.max(1, flickable.contentHeight))
    readonly property bool needed: ratio < 1
    readonly property bool active: flickable.moving || hover.hovered || drag.active

    visible: needed
    opacity: active || idle.running ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: active ? Theme.fast : Theme.medium } }

    // Keeps the bar up for a moment after scrolling stops.
    Timer {
        id: idle
        interval: 900
        running: false
    }
    Connections {
        target: root.flickable
        function onContentYChanged() { idle.restart() }
    }

    HoverHandler { id: hover }

    Rectangle {
        id: thumb
        readonly property real travel: root.height - height
        readonly property real maxY: Math.max(1, root.flickable.contentHeight - root.flickable.height)
        anchors.right: parent.right
        width: hover.hovered || drag.active ? 8 : 5
        height: Math.max(36, root.height * root.ratio)
        y: travel * Math.min(1, Math.max(0, (root.flickable.contentY - root.flickable.originY) / maxY))
        radius: width / 2
        color: drag.active ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(1, 1, 1, hover.hovered ? 0.45 : 0.3)
        Behavior on width { NumberAnimation { duration: Theme.fast } }
        Behavior on color { ColorAnimation { duration: Theme.fast } }

        DragHandler {
            id: drag
            target: null
            yAxis.enabled: true
            xAxis.enabled: false
            property real startY: 0
            onActiveChanged: if (active) startY = root.flickable.contentY - root.flickable.originY
            onTranslationChanged: {
                const f = root.flickable;
                const perPixel = thumb.maxY / Math.max(1, thumb.travel);
                f.contentY = f.originY + Math.max(0, Math.min(thumb.maxY, startY + translation.y * perPixel));
            }
        }
    }
}
