import QtQuick
import QtQuick.Window
import dev.pxldi.prism

// The mini player: a small window with the cover, the song and the
// controls, kept above other windows. It opens in place of the main window
// (Alt+Shift+M or the player's button) and hands back to it.
Window {
    id: mini

    property var colors: []
    property color accent
    // Kept above other windows; the pin turns that off.
    property bool pinned: true
    signal expand

    readonly property var track: JSON.parse(Backend.nowJson)
    readonly property real radius: 12
    readonly property real length: Backend.duration > 0 ? Backend.duration : (track?.duration ?? 0)

    // KWin finds the window by this title (Backend.keepWindowAbove).
    title: "prism mini player"
    width: 420
    height: 132
    minimumWidth: width
    maximumWidth: width
    minimumHeight: height
    maximumHeight: height
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    // Declared inside the main window, it would be that window's transient
    // child, and KWin minimizes those along with their parent.
    transientParent: null
    color: "transparent"

    // KWin only sees the window once it is mapped, so the script waits a
    // moment. It also moves the window to the bottom right each time: KWin
    // places a window shown again anew, in the middle.
    onVisibleChanged: if (visible) settle.restart()
    Timer {
        id: settle
        interval: 200
        onTriggered: {
            Backend.keepWindowAbove(mini.title, mini.pinned, true);
            Backend.windowShadow(mini.radius, true);
        }
    }
    onPinnedChanged: Backend.keepWindowAbove(title, pinned, false)
    onClosing: mini.expand()

    Shortcut {
        sequence: "Alt+Shift+M"
        onActivated: mini.expand()
    }
    Shortcut {
        sequence: "Space"
        onActivated: Backend.togglePause()
    }

    MeshGradient {
        anchors.fill: parent
        colors: mini.colors
        cornerRadius: mini.radius
        active: mini.visible
        shade: 0.5
    }
    // Darker on the left, behind the text, so it reads on light covers too.
    Rectangle {
        anchors.fill: parent
        radius: mini.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.35) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.15) }
        }
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
    }

    // A drag anywhere but on a button moves the window.
    DragHandler {
        target: null
        onActiveChanged: if (active) mini.startSystemMove()
    }

    Image {
        id: cover
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 104
        height: 104
        source: {
            void Backend.coversVersion;
            return Backend.coverUrl(mini.track?.coverId ?? "", 208, 16);
        }
        sourceSize: Qt.size(208, 208)
        asynchronous: true
        smooth: true
        mipmap: true
        Rectangle {
            anchors.fill: parent
            z: -1
            radius: 8
            color: Qt.rgba(1, 1, 1, 0.08)
        }
    }

    Column {
        id: text
        anchors.left: cover.right
        anchors.leftMargin: 14
        anchors.right: buttons.left
        anchors.rightMargin: 8
        y: 16
        spacing: 2
        Text {
            width: parent.width
            text: mini.track?.title ?? qsTr("Nothing playing")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 15
            font.weight: Font.Bold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: mini.track?.artist ?? ""
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: 13
            elide: Text.ElideRight
        }
    }

    // Top right: keep above, and back to the full window.
    Row {
        id: buttons
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 8
        spacing: 0
        IconButton {
            width: 30; height: 30
            icon: Icons.pin
            iconSize: 16
            active: mini.pinned
            activeColor: mini.accent
            onClicked: mini.pinned = !mini.pinned
        }
        IconButton {
            width: 30; height: 30
            icon: Icons.openFull
            iconSize: 16
            onClicked: mini.expand()
        }
    }

    Row {
        id: controls
        anchors.left: text.left
        anchors.leftMargin: -6
        anchors.bottom: progress.top
        anchors.bottomMargin: 6
        spacing: 4
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            width: 34; height: 34
            icon: Icons.prev
            iconSize: 18
            onClicked: Backend.previous()
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            width: 38; height: 38
            icon: Backend.playing ? Icons.pause : Icons.play
            iconSize: 18
            color: "black"
            hoverColor: "black"
            background: "white"
            hoverBackground: "white"
            onClicked: Backend.togglePause()
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            width: 34; height: 34
            icon: Icons.next
            iconSize: 18
            onClicked: Backend.next()
        }
        LikeButton {
            anchors.verticalCenter: parent.verticalCenter
            track: mini.track
            accent: mini.accent
        }
    }

    // How far the song is, as a thin line; a click seeks.
    Item {
        id: progress
        anchors.left: text.left
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: parent.height - 22
        height: 12
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 3
            radius: 1.5
            color: Qt.rgba(1, 1, 1, 0.18)
            Rectangle {
                width: parent.width * (mini.length > 0 ? Math.min(1, Backend.position / mini.length) : 0)
                height: parent.height
                radius: parent.radius
                color: "white"
            }
        }
        TapHandler {
            onTapped: point => Backend.seek(point.position.x / progress.width)
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }
}
