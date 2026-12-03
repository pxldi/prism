import QtQuick
import QtQuick.Effects
import QtQuick.Window
import dev.pxldi.prism

Window {
    id: window

    width: Backend.windowWidth
    height: Backend.windowHeight
    minimumWidth: 960
    minimumHeight: 600
    visible: true
    title: album ? album.name + " – prism" : "prism"
    // Transparent so KWin's blur-behind shows through the backdrop.
    color: "transparent"

    readonly property var albums: JSON.parse(Backend.albumsJson)
    readonly property var album: JSON.parse(Backend.albumJson)
    readonly property int sidebarWidth: Math.max(280, Math.min(360, width * 0.24))
    // Ctrl+L switches the layout: "classic" (bars to the edges) or
    // "floating" (islands with margins, capsule player).
    property string look: Backend.look
    readonly property bool floating: look !== "classic"
    // Ctrl+E cycles the glass edge, see GlassPanel.edge.
    property string edge: Backend.edge
    readonly property var coverColors: JSON.parse(Backend.colorsJson)
    readonly property int margin: floating ? 14 : Theme.gap
    readonly property real panelRadius: floating ? 26 : Theme.radius
    readonly property int playerHeight: floating ? 72 : 92
    readonly property int playerBottom: floating ? 18 : Theme.gap
    readonly property Item panelTint: backdropStyle === "panels" ? panelMesh : null
    // Ctrl+B cycles through the backdrop styles while the look is undecided.
    property string backdropStyle: Backend.backdropStyle

    Component.onCompleted: Backend.enableWindowBlur(true)

    // Everything the glass panels blur: backdrop plus the scrolling page.
    Item {
        id: scene
        anchors.fill: parent

        Backdrop {
            anchors.fill: parent
            style: window.backdropStyle
            scroll: page.contentY
            colors: JSON.parse(Backend.colorsJson)
            animate: window.active
            cover: window.album?.cover ?? ""
            tint: Backend.tint
            accent: Backend.accent
        }

        Flickable {
            id: page
            x: window.sidebarWidth + window.margin * 2
            width: parent.width - x - (window.floating ? 0 : Theme.gap)
            height: parent.height
            contentHeight: albumPage.height
            boundsBehavior: Flickable.StopAtBounds
            maximumFlickVelocity: 3200
            clip: true

            // Content fades out in the gaps above the top bar and below the
            // player bar, where it would otherwise show unblurred.
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: gapMask
                // A threshold in the middle with full spread maps mask alpha
                // to output alpha smoothly; the defaults cut hard at zero.
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            AlbumPage {
                id: albumPage
                width: page.width
                album: window.album
                accent: Backend.accent
                bottomInset: window.playerHeight + window.playerBottom + (window.floating ? 24 : 0)
                opacity: 0

                // Each new album slides in from slightly below.
                transform: Translate { id: slide; y: 0 }
                Connections {
                    target: Backend
                    function onAlbumJsonChanged() { enter.restart() }
                }
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: albumPage; property: "opacity"; from: 0; to: 1; duration: Theme.slow; easing.type: Easing.OutCubic }
                    NumberAnimation { target: slide; property: "y"; from: 24; to: 0; duration: Theme.slow; easing.type: Easing.OutCubic }
                    ScriptAction { script: page.contentY = 0 }
                }
            }
        }
    }

    Item {
        id: gapMask
        width: page.width
        height: page.height
        visible: false
        layer.enabled: true
        Rectangle {
            width: parent.width
            // Floating: the capsule player leaves the bottom edge open, so
            // nothing needs hiding there.
            height: parent.height - (window.floating ? 0 : Theme.gap)
            gradient: Gradient {
                // Nothing shows in the gap above the top bar once it is out.
                GradientStop { position: 0.0; color: topBar.visible ? "transparent" : "white" }
                GradientStop { position: window.margin / gapMask.height; color: topBar.visible ? "transparent" : "white" }
                GradientStop { position: (window.margin + 30) / gapMask.height; color: "white" }
                // Scroll edge effect: in the floating layout the page fades
                // out behind the capsule player instead of ending at a bar.
                GradientStop {
                    position: window.floating ? 1 - 140 / gapMask.height : 0.999
                    color: "white"
                }
                GradientStop {
                    position: 1.0
                    color: window.floating ? Qt.rgba(1, 1, 1, 0.15) : "white"
                }
            }
        }
    }

    // The mesh the panels sample in the "panels" style. Hidden: only the
    // panels show it.
    MeshGradient {
        id: panelMesh
        width: window.width
        height: window.height
        visible: false
        colors: JSON.parse(Backend.colorsJson)
        fallback: Backend.tint
        active: window.backdropStyle === "panels" && window.active
    }

    Shortcut {
        sequence: "Ctrl+B"
        onActivated: {
            const styles = ["mesh", "soft", "panels", "header", "black", "full"];
            window.backdropStyle = styles[(styles.indexOf(window.backdropStyle) + 1) % styles.length];
        }
    }

    Shortcut {
        sequence: "Ctrl+E"
        onActivated: {
            const edges = ["plain", "grain", "prism", "aurora", "lens"];
            window.edge = edges[(edges.indexOf(window.edge) + 1) % edges.length];
        }
    }

    Shortcut {
        sequence: "Ctrl+L"
        onActivated: {
            const looks = ["classic", "floating"];
            window.look = looks[(looks.indexOf(window.look) + 1) % looks.length];
        }
    }

    Sidebar {
        x: window.margin
        y: window.margin
        width: window.sidebarWidth
        // Floating: the sidebar runs the full height, the player floats
        // over the page only.
        height: window.floating ? window.height - window.margin * 2
                                : window.height - window.playerHeight - Theme.gap * 3
        backdrop: scene
        radius: window.panelRadius
        edge: window.edge
        coverColors: window.coverColors
        tintSource: window.panelTint
        albums: window.albums
        currentId: window.album?.id ?? ""
        accent: Backend.accent
        onAlbumClicked: id => Backend.openAlbum(id)
    }

    // Sticky top bar. It grows out of the album's play button: while the
    // page scrolls, the big button shrinks to the bar button's size, and once
    // it reaches the bar's spot the capsule unrolls to the right from it.
    readonly property real barButton: 44
    readonly property real dockAt: albumPage.playCenterY - (window.margin + topBar.height / 2)
    readonly property bool docked: page.contentY >= dockAt && page.contentHeight > page.height

    Binding {
        target: albumPage
        property: "playScale"
        value: {
            const t = Math.max(0, Math.min(1, (page.contentY - (window.dockAt - 90)) / 90));
            return 1 - (1 - window.barButton / albumPage.playSize) * t;
        }
    }
    Binding {
        target: albumPage
        property: "playHidden"
        value: topBar.opacity > 0
    }

    GlassPanel {
        id: topBar
        backdrop: scene
        tintSource: window.panelTint
        edge: window.edge
        accent: Backend.accent
        coverColors: window.coverColors
        // Collapsed, the capsule is a circle centered on the album's play
        // button (32 px into the page plus half its 58 px).
        readonly property real buttonCenterX: page.x + 32 + albumPage.playSize / 2
        readonly property real fullWidth: page.x + page.width - x - 24 - (window.floating ? window.margin : 0)
        x: buttonCenterX - height / 2
        y: window.margin
        height: 60
        width: height
        radius: window.floating ? height / 2 : Theme.radius
        opacity: 0
        visible: opacity > 0
        fill: Qt.rgba(Backend.tint.r, Backend.tint.g, Backend.tint.b, 0.35)

        IconButton {
            id: barPlay
            x: (topBar.height - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: window.barButton; height: window.barButton
            icon: Icons.play
            iconSize: 20
            color: "#0b0b10"
            hoverColor: "#0b0b10"
            background: Backend.accent
            hoverBackground: Qt.lighter(Backend.accent, 1.12)
        }
        Text {
            id: barTitle
            anchors.left: barPlay.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            text: window.album?.name ?? ""
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 22
            font.weight: Font.Bold
            elide: Text.ElideRight
            opacity: 0
            transform: Translate { id: titleShift; x: -16 }
        }

        states: State {
            name: "docked"
            when: window.docked
            PropertyChanges { topBar.opacity: 1; topBar.width: topBar.fullWidth }
            PropertyChanges { barTitle.opacity: 1; titleShift.x: 0 }
        }
        transitions: [
            Transition {
                to: "docked"
                SequentialAnimation {
                    PropertyAction { target: topBar; property: "opacity" }
                    ParallelAnimation {
                        NumberAnimation { target: topBar; property: "width"; duration: 460; easing.type: Easing.OutQuint }
                        SequentialAnimation {
                            PauseAnimation { duration: 120 }
                            ParallelAnimation {
                                NumberAnimation { target: barTitle; property: "opacity"; duration: 260 }
                                NumberAnimation { target: titleShift; property: "x"; duration: 340; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }
            },
            Transition {
                from: "docked"
                SequentialAnimation {
                    ParallelAnimation {
                        NumberAnimation { target: barTitle; property: "opacity"; duration: 120 }
                        NumberAnimation { target: titleShift; property: "x"; duration: 160 }
                        NumberAnimation { target: topBar; property: "width"; duration: 300; easing.type: Easing.InOutCubic }
                    }
                    PropertyAction { target: topBar; property: "opacity" }
                }
            }
        ]
    }

    PlayerBar {
        backdrop: scene
        tintSource: window.panelTint
        edge: window.edge
        coverColors: window.coverColors
        compact: window.floating
        // Floating: a capsule centered over the page.
        width: window.floating ? Math.min(page.width - 48 - window.margin, 900) : window.width - Theme.gap * 2
        x: window.floating ? page.x + (page.width - window.margin - width) / 2 : Theme.gap
        y: window.height - height - window.playerBottom
        height: window.playerHeight
        radius: window.floating ? height / 2 : Theme.radius
        album: window.album
        accent: Backend.accent
    }

    // Connection errors and the first load.
    Rectangle {
        anchors.centerIn: parent
        width: statusText.implicitWidth + 40
        height: 44
        radius: 22
        color: Qt.rgba(0, 0, 0, 0.45)
        visible: Backend.status !== ""
        Text {
            id: statusText
            anchors.centerIn: parent
            text: Backend.status
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 14
        }
    }

    // tools/shot: wait until loading is done, then save a frame and quit.
    Timer {
        id: shotTimer
        interval: Backend.shotDelay
        running: Backend.shotPath !== "" && !Backend.busy
        onTriggered: {
            if (Backend.shotScroll > 0)
                page.contentY = Math.min(Backend.shotScroll, page.contentHeight - page.height);
            shotGrab.start();
        }
    }
    Timer {
        id: shotGrab
        interval: Backend.shotSettle
        onTriggered: window.contentItem.grabToImage(result => {
            result.saveToFile(Backend.shotPath);
            Qt.quit();
        })
    }
}
