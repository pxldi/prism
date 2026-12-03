import QtQuick
import QtQuick.Effects

// Now playing, transport controls and volume. No playback yet: the bar shows
// the first track of the open album so the layout can be judged.
GlassPanel {
    id: root

    property var album: null
    property color accent
    readonly property var track: album?.tracks?.[0] ?? null
    property bool playing: false
    property real progress: 0.34
    property real volume: 0.7
    // Capsule form for the floating layout: round cover, tighter controls.
    property bool compact: false
    readonly property int inset: compact ? 10 : 12
    readonly property int thumbSize: height - inset * 2

    fill: Qt.rgba(1, 1, 1, 0.07)

    // Left: cover, title, artist.
    Item {
        id: nowPlaying
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(parent.width * 0.3, 360)
        height: root.thumbSize

        Image {
            id: thumb
            width: root.thumbSize; height: root.thumbSize
            source: root.album?.cover ?? ""
            sourceSize: Qt.size(120, 120)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        // Concentric with the panel: the bar's radius minus the inset, which
        // makes the cover a circle in the capsule.
        Rectangle {
            id: thumbMask
            width: root.thumbSize; height: root.thumbSize
            radius: Math.max(6, root.radius - root.inset)
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            width: root.thumbSize; height: root.thumbSize
            source: thumb
            maskEnabled: true
            maskSource: thumbMask
        }

        Column {
            anchors.left: thumb.right
            anchors.leftMargin: 14
            anchors.right: heart.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                width: parent.width
                text: root.track?.title ?? ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: root.track?.artist ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 13
                elide: Text.ElideRight
            }
        }
        IconButton {
            id: heart
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            icon: Icons.heartOutline
            iconSize: 19
        }
    }

    // Center: transport and progress.
    Column {
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.4, 620)
        spacing: root.compact ? 2 : 6

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.compact ? 8 : 14
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.shuffle; iconSize: 19 }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.prev; iconSize: 22 }
            IconButton {
                width: root.compact ? 36 : 42; height: width
                icon: root.playing ? Icons.pause : Icons.play
                iconSize: 22
                color: "#0b0b10"
                hoverColor: "#0b0b10"
                background: Theme.text
                hoverBackground: "white"
                hoverScale: 1.08
                onClicked: root.playing = !root.playing
            }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.next; iconSize: 22 }
            IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.repeat; iconSize: 19 }
        }

        Row {
            width: parent.width
            spacing: 10
            Text {
                width: 40
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: Icons.duration((root.track?.duration ?? 0) * root.progress)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
            Slider {
                width: parent.width - 100
                anchors.verticalCenter: parent.verticalCenter
                value: root.progress
                accent: root.accent
                onMoved: v => root.progress = v
            }
            Text {
                width: 40
                anchors.verticalCenter: parent.verticalCenter
                text: Icons.duration(root.track?.duration ?? 0)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }
    }

    // Right: queue and volume.
    Row {
        anchors.right: parent.right
        anchors.rightMargin: root.compact ? 26 : 20
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.queue; iconSize: 19 }
        IconButton { anchors.verticalCenter: parent.verticalCenter; icon: Icons.volume; iconSize: 19 }
        Slider {
            anchors.verticalCenter: parent.verticalCenter
            width: root.compact ? 80 : 110
            value: root.volume
            accent: root.accent
            onMoved: v => root.volume = v
        }
    }

    // A thin track that grows on hover; the filled part takes the cover's accent.
    component Slider: Item {
        id: slider
        property real value
        property color accent
        signal moved(real value)
        height: 16

        readonly property bool active: sliderMouse.containsMouse || sliderMouse.pressed

        Rectangle {
            id: groove
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: slider.active ? 6 : 4
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.22)
            Behavior on height { NumberAnimation { duration: Theme.fast } }

            Rectangle {
                width: parent.width * slider.value
                height: parent.height
                radius: parent.radius
                color: slider.active ? slider.accent : Theme.text
                Behavior on color { ColorAnimation { duration: Theme.fast } }
            }
        }
        Rectangle {
            x: groove.width * slider.value - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 13; height: 13; radius: 6.5
            color: "white"
            scale: slider.active ? 1 : 0
            Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutBack } }
        }
        MouseArea {
            id: sliderMouse
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: m => slider.moved(Math.max(0, Math.min(1, m.x / width)))
            onPositionChanged: m => { if (pressed) slider.moved(Math.max(0, Math.min(1, m.x / width))) }
        }
    }
}
