import QtQuick
import dev.pxldi.prism

// Sticky top bar that grows out of the album's play button and turns back
// into it.
//
// One value, `dock`, drives the morph and follows the scroll position
// through an eased animation that retargets mid-way. The bar's button is a
// separate item from the glass capsule: docked, it sits in the bar; leaving,
// the capsule rolls up into a circle while the button travels to wherever
// the album's button is on the page right now and grows to its size. At
// dock = 0 both buttons match and the album's takes over.
//
// The item fills the window; its children use window coordinates.
Item {
    id: root

    required property Item backdrop
    // An AlbumPage: a ListView with scrollY, maxScrollY and scrollTo().
    required property Item page
    required property Item albumPage
    property Item tintSource: null
    property Item blurSource: null
    // The window's sharp scene capture, for the liquid glass.
    property Item sharpSource: null
    property string edge: "plain"
    property color accent: "#788cff"
    property var coverColors: []
    property string title
    // Center of the album's play button on the x axis, in window coordinates.
    property real buttonCenterX
    // Window y of the bar's center, where the album's button docks.
    property real dockCenterY
    // Right edge the capsule unrolls to.
    property real rightEdge

    readonly property real barHeight: 60
    readonly property real button: 44
    readonly property real dockAt: albumPage.playCenterY - dockCenterY
    readonly property bool past: page.scrollY >= dockAt && page.maxScrollY > 0

    property real dock: past ? 1 : 0
    Behavior on dock {
        enabled: !root.instant && !Backend.busy
        NumberAnimation { duration: 440; easing.type: Easing.OutCubic }
    }
    // Loading a page: the new model arrives through bindings before any
    // handler runs, so the bar stops animating while the page loads and for
    // a moment after.
    Connections {
        target: Backend
        function onBusyChanged() {
            if (!Backend.busy)
                root.resetForNewPage();
        }
    }
    // A new page is not a scroll: the bar goes without morphing into the
    // new page's play button.
    // Held for a moment: the ListView settles its position for the new
    // model a few events later than the switch itself.
    property bool instant: false
    function resetForNewPage() {
        instant = true;
        instantEnd.restart();
    }
    Timer {
        id: instantEnd
        interval: 300
        onTriggered: root.instant = false
    }

    readonly property bool shown: past || dock > 0.001

    // Where the album's button is now, and how big.
    readonly property real albumY: page.y + albumPage.playCenterY - page.scrollY
    readonly property real albumSize: albumPage.playSize * albumPage.playScale
    // The bar's button: at the bar when docked, on the album's button when
    // not. Above the bar (scrolled past fast) it simply stays at the bar.
    readonly property real buttonY: albumY > dockCenterY
        ? dockCenterY + (albumY - dockCenterY) * (1 - dock) : dockCenterY
    readonly property real buttonSize: button + (albumSize - button) * (1 - dock)

    visible: shown

    Binding {
        target: root.albumPage
        property: "playScale"
        value: {
            const t = Math.max(0, Math.min(1, (root.page.scrollY - (root.dockAt - 90)) / 90));
            return 1 - (1 - root.button / root.albumPage.playSize) * t;
        }
    }
    Binding {
        target: root.albumPage
        property: "playOpacity"
        value: root.shown ? 0 : 1
    }

    GlassPanel {
        id: capsule
        backdrop: root.backdrop
        // Liquid glass like the player: it is opaque inside its shape, so a
        // translucent window does not show the page through the bar.
        liquid: true
        sharpSource: root.sharpSource
        tintSource: root.tintSource
        blurSource: root.blurSource
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        // Rolled up, the glass circle shrinks onto the button, so only the
        // button is left when it lands on the page.
        readonly property real shrink: 0.74 + 0.26 * Math.min(1, root.dock * 1.6)
        x: root.buttonCenterX - height / 2
        y: root.buttonY - height / 2
        height: root.barHeight * shrink
        width: height + Math.max(0, root.rightEdge - x - height) * root.dock
        radius: height / 2
        opacity: Math.min(1, root.dock * 2.5)
        // Docked over the page, the bar keeps clicks and hover from the
        // rows below it.
        HoverHandler { blocking: true; enabled: root.dock > 0.5 }
        MouseArea {
            anchors.fill: parent
            enabled: root.dock > 0.5
            acceptedButtons: Qt.AllButtons
        }
    }

    IconButton {
        id: barPlay
        width: root.buttonSize
        height: root.buttonSize
        x: root.buttonCenterX - width / 2
        y: root.buttonY - height / 2
        icon: root.albumPage.queued && Backend.playing ? Icons.pause : Icons.play
        iconSize: 26 * root.buttonSize / root.albumPage.playSize
        onClicked: root.albumPage.queued ? Backend.togglePause() : Backend.playAlbum(0)
        color: "#0b0b10"
        hoverColor: "#0b0b10"
        background: root.accent
        hoverBackground: Qt.lighter(root.accent, 1.12)
    }

    Text {
        id: barTitle
        readonly property real shown: Math.max(0, Math.min(1, (root.dock - 0.35) / 0.65))
        x: barPlay.x + barPlay.width + 14 - 10 * (1 - shown)
        width: Math.max(0, capsule.x + capsule.width - 20 - x)
        anchors.verticalCenter: barPlay.verticalCenter
        text: root.title
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 21
        font.weight: Font.Bold
        elide: Text.ElideRight
        opacity: shown
    }
}
