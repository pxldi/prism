import QtQuick
import dev.pxldi.prism
import QtQuick.Effects
import QtQuick.Layouts

// The playing song, transport controls and volume.
GlassPanel {
    id: root

    property var album: null
    // The queue panel's state lives in Main; the bar only toggles it.
    property bool queueOpen: false
    property bool lyricsOpen: false
    signal toggleLyrics
    // A click on the bar, away from its controls, opens the now-playing
    // view.
    signal toggleNowPlaying
    // What the floating pill shows of the extras chosen in Settings (UI).
    // Everything else in its row has a fixed width, about 460 px plus the
    // title block, so the extras are taken in order of use (the times, an
    // inline volume slider, the sleep timer, the mini player button) for as
    // long as the seek bar keeps 140 px. The title block narrows first. A
    // volume slider that does not fit opens over its icon instead.
    readonly property var fit: {
        const base = 462, seekMin = 140;
        let room = width - base - seekMin - 232;
        const out = { wideTitle: true, times: false, inlineVolume: false, sleep: false, mini: false };
        if (room < 0) {
            out.wideTitle = false;
            room += 62;
        }
        const wanted = [
            ["times", Backend.pillTimes, 72],
            ["inlineVolume", Backend.pillVolume === "inline", 74],
            ["sleep", Backend.pillSleep || SleepTimer.running, 38],
            ["mini", Backend.pillMini, 38],
        ];
        for (const [key, want, w] of wanted) {
            if (want && room >= w) {
                out[key] = true;
                room -= w;
            }
        }
        return out;
    }
    signal toggleQueue
    signal openMini
    // The playing track, or null before anything was played.
    readonly property var track: JSON.parse(Backend.nowJson)
    // The bar floats over the page: clicks and hover on it must not reach
    // the rows below. Its controls sit above this and take their own
    // clicks; a click anywhere else opens the now-playing view, a
    // right-click the playing song's menu.
    HoverHandler { blocking: true; cursorShape: root.track ? Qt.PointingHandCursor : Qt.ArrowCursor }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: mouse => {
            if (!root.track)
                return;
            if (mouse.button === Qt.RightButton)
                Menus.open("song", { id: root.track.id, name: root.track.title, artistId: root.track.artistId,
                                     albumId: root.track.albumId, starred: root.track.starred },
                           this, mouse.x, mouse.y);
            else if (mouse.button === Qt.LeftButton)
                root.toggleNowPlaying();
        }
    }
    // Where the cover sits, for the now-playing view that grows out of it.
    readonly property real thumbRadius: compact ? thumbSize / 2 : Math.max(6, radius - inset)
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

            // Concentric with the panel: the bar's radius minus the inset.
            RoundImage {
                id: thumb
                width: root.thumbSize
                height: root.thumbSize
                radius: Math.max(6, root.radius - root.inset)
                source: root.track?.cover ?? ""
            }

            Column {
                anchors.left: thumb.right
                anchors.leftMargin: 14
                anchors.right: heart.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    width: Math.min(parent.width, implicitWidth)
                    text: root.track?.title ?? qsTr("Nothing playing")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: Math.min(parent.width, implicitWidth)
                    text: root.track?.artist ?? ""
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }
            LikeButton {
                id: heart
                track: root.track
                accent: root.accent
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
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
                    active: Backend.shuffle
                    activeColor: root.accent
                    showDot: true
                    onClicked: Backend.toggleShuffle()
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
                    icon: Backend.repeat === "one" ? Icons.repeatOne : Icons.repeat
                    active: Backend.repeat !== "off"
                    activeColor: root.accent
                    showDot: true
                    onClicked: Backend.cycleRepeat()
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
                LineSlider {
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
                icon: Icons.miniPlayer
                onClicked: root.openMini()
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.mic
                active: root.lyricsOpen
                activeColor: root.accent
                showDot: true
                onClicked: root.toggleLyrics()
                iconSize: 19
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.queue
                active: root.queueOpen
                activeColor: root.accent
                showDot: true
                onClicked: root.toggleQueue()
                iconSize: 19
            }
            IconButton {
                id: sleepButton
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.moon
                active: SleepTimer.running
                activeColor: root.accent
                showDot: true
                onClicked: Menus.open("sleep", {}, sleepButton, 0, 0)
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.volume
                iconSize: 19
            }
            LineSlider {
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

        // A circle, concentric with the capsule's round ends.
        RoundImage {
            Layout.preferredWidth: root.thumbSize
            Layout.preferredHeight: root.thumbSize
            radius: root.thumbSize / 2
            source: root.track?.cover ?? ""
        }

        // Title and artist in a block of fixed width, so the heart keeps
        // its place at the block's right edge whatever the title's length.
        Item {
            Layout.leftMargin: 12
            Layout.preferredWidth: root.fit.wideTitle ? 232 : 170
            Layout.minimumWidth: 140
            Layout.fillHeight: true

            Column {
                anchors.left: parent.left
                anchors.right: pillHeart.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: Math.min(parent.width, implicitWidth)
                    text: root.track?.title ?? qsTr("Nothing playing")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: Math.min(parent.width, implicitWidth)
                    text: root.track?.artist ?? ""
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }
            LikeButton {
                id: pillHeart
                track: root.track
                accent: root.accent
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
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
                visible: root.fit.times
                text: Icons.duration(root.length * root.progress)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: {
                    "tnum": 1
                }
            }
            LineSlider {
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
                visible: root.fit.times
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
                active: Backend.shuffle
                activeColor: root.accent
                showDot: true
                onClicked: Backend.toggleShuffle()
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Backend.repeat === "one" ? Icons.repeatOne : Icons.repeat
                active: Backend.repeat !== "off"
                activeColor: root.accent
                showDot: true
                onClicked: Backend.cycleRepeat()
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.fit.mini
                icon: Icons.miniPlayer
                onClicked: root.openMini()
                iconSize: 17
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.mic
                active: root.lyricsOpen
                activeColor: root.accent
                showDot: true
                onClicked: root.toggleLyrics()
                iconSize: 18
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.queue
                active: root.queueOpen
                activeColor: root.accent
                showDot: true
                onClicked: root.toggleQueue()
                iconSize: 18
            }
            // The sleep timer, where it is chosen and fits (see fit).
            IconButton {
                id: pillSleepButton
                anchors.verticalCenter: parent.verticalCenter
                visible: root.fit.sleep
                icon: Icons.moon
                active: SleepTimer.running
                activeColor: root.accent
                showDot: true
                onClicked: Menus.open("sleep", {}, pillSleepButton, 0, 0)
                iconSize: 17
            }
            // The volume: a slider next to the icon where it is chosen and
            // fits (see fit), else a popup over the icon, shown while the
            // pointer is on either. The wheel over the icon turns it too.
            IconButton {
                id: pillVolume
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.volume
                iconSize: 18
                HoverHandler {
                    id: pillVolumeHover
                }
                WheelHandler {
                    onWheel: event => Backend.setOutputVolume(Math.max(0, Math.min(1, root.volume + event.angleDelta.y / 2400)))
                }

                // Reaches down to the icon, so moving up from it onto the
                // slider never leaves the hover area.
                Item {
                    id: volumePopup
                    readonly property bool shown: !root.fit.inlineVolume
                        && (pillVolumeHover.hovered || popupHover.hovered || popupSlider.active)
                    anchors.bottom: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 148 + 14
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.fast
                        }
                    }
                    HoverHandler {
                        id: popupHover
                    }
                    Rectangle {
                        width: parent.width
                        height: 148
                        radius: width / 2
                        color: Qt.rgba(0.07, 0.07, 0.09, 0.94)
                        border.width: 1
                        border.color: Theme.glassRimTop
                        // The horizontal slider turned upright: it fills
                        // from the bottom, and Qt maps the pointer into the
                        // turned frame, so dragging works as it is.
                        LineSlider {
                            id: popupSlider
                            anchors.centerIn: parent
                            width: parent.height - 36
                            rotation: -90
                            value: root.volume
                            accent: root.accent
                            onMoved: v => Backend.setOutputVolume(v)
                        }
                    }
                }
            }
            LineSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: 72
                visible: root.fit.inlineVolume
                value: root.volume
                accent: root.accent
                onMoved: v => Backend.setOutputVolume(v)
            }
        }
    }
}
