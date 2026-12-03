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
    readonly property int playerHeight: 92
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
            x: window.sidebarWidth + Theme.gap * 2
            width: parent.width - x - Theme.gap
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
            }

            AlbumPage {
                id: albumPage
                width: page.width
                album: window.album
                accent: Backend.accent
                bottomInset: window.playerHeight + Theme.gap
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
            height: parent.height - Theme.gap
            gradient: Gradient {
                GradientStop { position: 0.0; color: topBar.reveal > 0 ? "transparent" : "white" }
                GradientStop { position: Theme.gap * 2 / gapMask.height; color: "white" }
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
            const styles = ["mesh", "panels", "header", "black", "full"];
            window.backdropStyle = styles[(styles.indexOf(window.backdropStyle) + 1) % styles.length];
        }
    }

    Sidebar {
        x: Theme.gap
        y: Theme.gap
        width: window.sidebarWidth
        height: window.height - window.playerHeight - Theme.gap * 3
        backdrop: scene
        tintSource: window.panelTint
        albums: window.albums
        currentId: window.album?.id ?? ""
        accent: Backend.accent
        onAlbumClicked: id => Backend.openAlbum(id)
    }

    // Sticky top bar: appears once the album header scrolls away.
    GlassPanel {
        id: topBar
        backdrop: scene
        tintSource: window.panelTint
        x: page.x
        y: Theme.gap
        width: page.width
        height: 64
        readonly property real reveal: Math.max(0, Math.min(1, (page.contentY - 200) / 120))
        opacity: reveal
        visible: reveal > 0
        fill: Qt.rgba(Backend.tint.r, Backend.tint.g, Backend.tint.b, 0.35)

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            IconButton {
                width: 44; height: 44
                icon: Icons.play
                iconSize: 20
                color: "#0b0b10"
                hoverColor: "#0b0b10"
                background: Backend.accent
                hoverBackground: Qt.lighter(Backend.accent, 1.12)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: window.album?.name ?? ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.Bold
            }
        }
    }

    PlayerBar {
        backdrop: scene
        tintSource: window.panelTint
        x: Theme.gap
        y: window.height - height - Theme.gap
        width: window.width - Theme.gap * 2
        height: window.playerHeight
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
        interval: 400
        onTriggered: window.contentItem.grabToImage(result => {
            result.saveToFile(Backend.shotPath);
            Qt.quit();
        })
    }
}
