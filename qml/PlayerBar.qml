import QtQuick
import dev.pxldi.prism
import QtQuick.Effects
import QtQuick.Layouts

// Now playing, transport controls and volume. No playback yet: the bar shows
// the first track of the open album so the layout can be judged.
GlassPanel {
    id: root

    property var album: null
    // The playing track, or null before anything was played.
    readonly property var track: JSON.parse(Backend.nowJson)
    readonly property bool playing: Backend.playing
    readonly property real length: Backend.duration > 0 ? Backend.duration : (track?.duration ?? 0)
    // While the progress bar is dragged it shows the drag, and the seek
    // happens on release, so mpv is not asked to seek on every pixel.
    property bool seeking: false
    property real seekValue: 0
    readonly property real progress: seeking ? seekValue : (length > 0 ? Math.min(1, Backend.position / length) : 0)
    readonly property real volume: Backend.volume
    // Capsule form for the floating layout: one row, round cover.
    property bool compact: false
    readonly property int inset: compact ? 10 : 12
    readonly property int thumbSize: height - inset * 2

    fill: Qt.rgba(1, 1, 1, 0.07)

    // Bar for the classic layout: three blocks across the full width.
    Item {
        anchors.fill: parent
        visible: !root.compact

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
                width: root.thumbSize
                height: root.thumbSize
                source: root.track?.cover ?? ""
                sourceSize: Qt.size(120, 120)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            // Concentric with the panel: the bar's radius minus the inset, which
            // makes the cover a circle in the capsule.
            Rectangle {
                id: thumbMask
                width: root.thumbSize
                height: root.thumbSize
                radius: Math.max(6, root.radius - root.inset)
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                width: root.thumbSize
                height: root.thumbSize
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
                    text: root.track?.title ?? qsTr("Nothing playing")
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
            spacing: 6

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.shuffle
                    iconSize: 19
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.prev
                    iconSize: 22
                    onClicked: Backend.previous()
                }
                IconButton {
                    width: 42
                    height: 42
                    icon: root.playing ? Icons.pause : Icons.play
                    iconSize: 22
                    color: "#0b0b10"
                    hoverColor: "#0b0b10"
                    background: Theme.text
                    hoverBackground: "white"
                    hoverScale: 1.08
                    onClicked: Backend.togglePause()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.next
                    iconSize: 22
                    onClicked: Backend.next()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.repeat
                    iconSize: 19
                }
            }

            Row {
                width: parent.width
                spacing: 10
                Text {
                    width: 40
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: Icons.duration(root.length * root.progress)
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.features: {
                        "tnum": 1
                    }
                }
                Slider {
                    width: parent.width - 100
                    anchors.verticalCenter: parent.verticalCenter
                    value: root.progress
                    accent: root.accent
                    onMoved: v => {
                        root.seeking = true;
                        root.seekValue = v;
                    }
                    onReleased: {
                        Backend.seek(root.seekValue);
                        root.seeking = false;
                    }
                }
                Text {
                    width: 40
                    anchors.verticalCenter: parent.verticalCenter
                    text: Icons.duration(root.length)
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 12
                    font.features: {
                        "tnum": 1
                    }
                }
            }
        }

        // Right: queue and volume.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.queue
                iconSize: 19
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.volume
                iconSize: 19
            }
            Slider {
                anchors.verticalCenter: parent.verticalCenter
                width: 110
                value: root.volume
                accent: root.accent
                onMoved: v => Backend.setOutputVolume(v)
            }
        }
    }

    // Pill for the floating layout: one row, everything on the same center
    // line. The cover is a circle concentric with the capsule's ends.
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.inset
        anchors.rightMargin: root.height / 2 - 6
        spacing: 0
        visible: root.compact

        Cover {
            Layout.preferredWidth: root.thumbSize
            Layout.preferredHeight: root.thumbSize
            radius: root.thumbSize / 2
        }

        // Title and artist; the heart sits right after the longer of the two.
        Item {
            Layout.leftMargin: 12
            Layout.preferredWidth: Math.min(titles.implicitWidth, 200) + 44
            Layout.minimumWidth: 120
            Layout.fillHeight: true

            Column {
                id: titles
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - 44)
                spacing: 2
                Text {
                    width: Math.min(implicitWidth, 200)
                    text: root.track?.title ?? qsTr("Nothing playing")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: Math.min(implicitWidth, 200)
                    text: root.track?.artist ?? ""
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }
            IconButton {
                anchors.left: titles.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 32
                height: 32
                icon: Icons.heartOutline
                iconSize: 18
            }
        }

        Item {
            Layout.preferredWidth: 16
        }

        Row {
            spacing: 6
            Layout.alignment: Qt.AlignVCenter
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.prev
                iconSize: 21
                onClicked: Backend.previous()
            }
            IconButton {
                width: 40
                height: 40
                icon: root.playing ? Icons.pause : Icons.play
                iconSize: 21
                color: "#0b0b10"
                hoverColor: "#0b0b10"
                background: Theme.text
                hoverBackground: "white"
                hoverScale: 1.08
                onClicked: Backend.togglePause()
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.next
                iconSize: 21
                onClicked: Backend.next()
            }
        }

        // Progress takes the remaining width, times on both sides.
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18
            spacing: 10
            Text {
                text: Icons.duration(root.length * root.progress)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: {
                    "tnum": 1
                }
            }
            Slider {
                Layout.fillWidth: true
                value: root.progress
                accent: root.accent
                onMoved: v => {
                    root.seeking = true;
                    root.seekValue = v;
                }
                onReleased: {
                    Backend.seek(root.seekValue);
                    root.seeking = false;
                }
            }
            Text {
                text: Icons.duration(root.length)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: {
                    "tnum": 1
                }
            }
        }

        Row {
            spacing: 2
            Layout.alignment: Qt.AlignVCenter
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.shuffle
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.repeat
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.queue
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.volume
                iconSize: 18
            }
            Slider {
                anchors.verticalCenter: parent.verticalCenter
                width: 72
                value: root.volume
                accent: root.accent
                onMoved: v => Backend.setOutputVolume(v)
            }
        }
    }

    // Round-cornered cover thumbnail.
    component Cover: Item {
        id: coverItem
        property real radius: 8
        Image {
            id: coverImg
            anchors.fill: parent
            source: root.track?.cover ?? ""
            sourceSize: Qt.size(120, 120)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        Rectangle {
            id: coverMask
            anchors.fill: parent
            radius: coverItem.radius
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            anchors.fill: parent
            source: coverImg
            maskEnabled: true
            maskSource: coverMask
        }
    }

    // A thin track that grows on hover; the filled part takes the cover's accent.
    component Slider: Item {
        id: slider
        property real value
        property color accent
        signal moved(real value)
        signal released
        height: 16

        readonly property bool active: sliderMouse.containsMouse || sliderMouse.pressed

        Rectangle {
            id: groove
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: slider.active ? 6 : 4
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.22)
            Behavior on height {
                NumberAnimation {
                    duration: Theme.fast
                }
            }

            Rectangle {
                width: parent.width * slider.value
                height: parent.height
                radius: parent.radius
                color: slider.active ? slider.accent : Theme.text
                Behavior on color {
                    ColorAnimation {
                        duration: Theme.fast
                    }
                }
            }
        }
        Rectangle {
            x: groove.width * slider.value - width / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            radius: 6.5
            color: "white"
            scale: slider.active ? 1 : 0
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.fast
                    easing.type: Easing.OutBack
                }
            }
        }
        MouseArea {
            id: sliderMouse
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: m => slider.moved(Math.max(0, Math.min(1, m.x / width)))
            onReleased: slider.released()
            onPositionChanged: m => {
                if (pressed)
                    slider.moved(Math.max(0, Math.min(1, m.x / width)));
            }
        }
    }
}
