import QtQuick

// Sticky top bar that grows out of the album's play button.
//
// One value, `dock`, drives the whole morph: the capsule's width, the title,
// and the cross-fade between the album's button and the bar's. It follows the
// scroll position through one eased animation that retargets mid-way, so fast
// scrolling in either direction cannot pull the parts apart.
GlassPanel {
    id: root

    required property Flickable page
    required property Item albumPage
    property string title
    property real fullWidth
    // Window y of the bar's center, where the album's button docks.
    property real dockCenterY

    readonly property real button: 44
    // Scroll offset at which the album's play button sits exactly on the
    // bar's button.
    readonly property real dockAt: albumPage.playCenterY - dockCenterY
    readonly property bool past: page.contentY >= dockAt && page.contentHeight > page.height

    property real dock: past ? 1 : 0
    Behavior on dock { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

    height: 60
    width: height + Math.max(0, fullWidth - height) * dock
    radius: height / 2
    // While docked the bar is fully there. Leaving, it fades as it shrinks,
    // so a fast scroll back never leaves a circle stranded at the top.
    opacity: past ? 1 : dock
    visible: opacity > 0.002

    // The album's button shrinks to the bar button's size on the last 90 px
    // before it docks, then hands over.
    Binding {
        target: root.albumPage
        property: "playScale"
        value: {
            const t = Math.max(0, Math.min(1, (root.page.contentY - (root.dockAt - 90)) / 90));
            return 1 - (1 - root.button / root.albumPage.playSize) * t;
        }
    }
    Binding {
        target: root.albumPage
        property: "playOpacity"
        value: root.past ? 0 : 1 - root.dock
    }

    IconButton {
        id: barPlay
        x: (root.height - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        width: root.button; height: root.button
        icon: Icons.play
        iconSize: 20
        color: "#0b0b10"
        hoverColor: "#0b0b10"
        background: root.accent
        hoverBackground: Qt.lighter(root.accent, 1.12)
    }

    Text {
        id: barTitle
        readonly property real shown: Math.max(0, Math.min(1, (root.dock - 0.35) / 0.65))
        anchors.left: barPlay.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 21
        font.weight: Font.Bold
        elide: Text.ElideRight
        opacity: shown
        transform: Translate { x: -10 * (1 - barTitle.shown) }
    }
}
