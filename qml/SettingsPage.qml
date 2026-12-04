import QtQuick
import dev.pxldi.prism

// Settings: account, playback, sound, appearance, lyrics, desktop, keys.
// Chips under the title jump to each section. Every change applies at once
// and is saved in the state file; the login stays in the keyring.
Item {
    id: root

    property int topInset: 0
    property int bottomInset: 0
    property color accent
    property bool blurAvailable: false
    readonly property alias flickable: list
    property bool canGoBack: false
    property bool canGoForward: false
    signal goBack
    signal goForward
    signal logout

    readonly property var devices: JSON.parse(Backend.audioDevicesJson)
    readonly property var eq: JSON.parse(Backend.equalizerJson)
    readonly property var eqLabels: ["31", "62", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
    readonly property var eqPresets: [
        { label: qsTr("Flat"), gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0] },
        { label: qsTr("Bass"), gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0] },
        { label: qsTr("Treble"), gains: [0, 0, 0, 0, 0, 1, 2, 4, 5, 6] },
        { label: qsTr("Vocal"), gains: [-2, -2, -1, 1, 3, 3, 2, 1, 0, -1] },
        { label: qsTr("Loudness"), gains: [5, 4, 2, 0, -1, -1, 0, 2, 4, 5] },
    ]
    function setBand(i, gain) {
        const gains = eq.slice();
        gains[i] = gain;
        Backend.setEqualizerGains(JSON.stringify(gains));
    }
    onVisibleChanged: if (visible) Backend.listAudioDevices()

    Flickable {
        id: list
        anchors.fill: parent
        contentHeight: column.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        clip: true

        Column {
            id: column
            width: list.width
            topPadding: root.topInset
            spacing: 6

            NavArrows {
                x: 24
                canGoBack: root.canGoBack
                canGoForward: root.canGoForward
                onGoBack: root.goBack()
                onGoForward: root.goForward()
            }
            Text {
                x: 32
                topPadding: 16
                bottomPadding: 8
                text: qsTr("Settings")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 32
                font.weight: Font.Black
            }
            // One chip per section, so a setting is a click away instead of
            // a scroll through the whole page.
            Flow {
                x: 32
                width: column.width - 64
                spacing: 8
                Repeater {
                    model: [
                        { label: qsTr("Playback"), section: playbackHeading },
                        { label: qsTr("Sound"), section: soundHeading },
                        { label: qsTr("Appearance"), section: appearanceHeading },
                        { label: qsTr("Lyrics"), section: lyricsHeading },
                        { label: qsTr("Desktop"), section: desktopHeading },
                        { label: qsTr("Keyboard"), section: keyboardHeading },
                        { label: qsTr("About"), section: aboutHeading },
                    ]
                    Pill {
                        required property var modelData
                        label: modelData.label
                        onClicked: list.contentY = Math.max(0, Math.min(modelData.section.y - root.topInset,
                                                                         list.contentHeight - list.height))
                    }
                }
            }

            Heading { text: qsTr("Account") }
            Row {
                x: 32
                width: column.width - 64
                spacing: 16
                Column {
                    width: parent.width - logoutButton.width - 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        width: parent.width
                        text: Backend.username
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: Backend.serverUrl
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }
                Pill {
                    id: logoutButton
                    label: qsTr("Log out")
                    onClicked: root.logout()
                }
            }

            Heading { id: playbackHeading; text: qsTr("Playback") }
            Label { text: qsTr("Volume leveling (ReplayGain)") }
            Row {
                x: 32
                spacing: 8
                Repeater {
                    model: [
                        { mode: "album", label: qsTr("Album") },
                        { mode: "track", label: qsTr("Track") },
                        { mode: "no", label: qsTr("Off") },
                    ]
                    Pill {
                        required property var modelData
                        label: modelData.label
                        selected: Backend.replaygain === modelData.mode
                        onClicked: Backend.setReplaygainMode(modelData.mode)
                    }
                }
            }
            Note { text: qsTr("Album keeps the loudness steps an album has between its songs; Track levels every song alike.") }

            Label { text: qsTr("Crossfade"); topPadding: 14 }
            Row {
                x: 32
                spacing: 8
                Repeater {
                    model: [0, 2, 4, 6, 8, 12]
                    Pill {
                        required property int modelData
                        label: modelData === 0 ? qsTr("Off") : qsTr("%1 s").arg(modelData)
                        selected: Math.round(Backend.crossfade) === modelData
                        onClicked: Backend.setCrossfadeSeconds(modelData)
                    }
                }
            }
            Note { text: qsTr("The end of a song fades into the start of the next. Songs that run into each other on an album play without a gap instead.") }

            Toggle {
                label: qsTr("Fade on pause, play and skip")
                checked: Backend.fades
                onToggled: Backend.setFadesEnabled(!Backend.fades)
            }
            Toggle {
                label: qsTr("Autoplay: keep playing similar songs when the queue ends")
                checked: Backend.autoplay
                onToggled: Backend.setAutoplayEnabled(!Backend.autoplay)
            }
            Note { text: qsTr("Songs like the one playing are added from your library, so the music does not stop.") }

            Heading { id: soundHeading; text: qsTr("Sound") }
            Label { text: qsTr("Equalizer") }
            Row {
                x: 32
                spacing: 8
                Repeater {
                    model: root.eqPresets
                    Pill {
                        required property var modelData
                        label: modelData.label
                        selected: modelData.gains.every((g, i) => Math.abs(g - (root.eq[i] ?? 0)) < 0.05)
                        onClicked: Backend.setEqualizerGains(JSON.stringify(modelData.gains))
                    }
                }
            }
            Row {
                id: bands
                x: 32
                width: Math.min(column.width - 64, 560)
                topPadding: 8
                Repeater {
                    model: 10
                    EqBand {}
                }
            }
            Note { text: qsTr("Drag a band, or double-click it to reset. Boosts turn the whole song down by as much, so nothing clips.") }

            Label { text: qsTr("Output"); topPadding: 14 }
            Repeater {
                model: root.devices
                Item {
                    id: device
                    required property var modelData
                    x: 24
                    width: column.width - 48
                    height: 40
                    readonly property bool selected: Backend.audioDevice === modelData.name
                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: deviceArea.containsMouse ? Theme.hover : "transparent"
                    }
                    Rectangle {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16; radius: 8
                        color: "transparent"
                        border.width: 2
                        border.color: device.selected ? root.accent : Theme.textFaint
                        Rectangle {
                            anchors.centerIn: parent
                            width: 8; height: 8; radius: 4
                            visible: device.selected
                            color: root.accent
                        }
                    }
                    Text {
                        x: 38
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 10
                        text: device.modelData.name === "auto" ? qsTr("Automatic") : device.modelData.description || device.modelData.name
                        color: device.selected ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: deviceArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Backend.setOutputDevice(device.modelData.name)
                    }
                }
            }

            Heading { id: appearanceHeading; text: qsTr("Appearance") }
            Label { text: qsTr("Layout") }
            Row {
                x: 32
                spacing: 8
                Repeater {
                    model: [
                        { look: "floating", label: qsTr("Floating") },
                        { look: "classic", label: qsTr("Classic") },
                    ]
                    Pill {
                        required property var modelData
                        label: modelData.label
                        selected: Backend.look === modelData.look
                        onClicked: Backend.setLookStyle(modelData.look)
                    }
                }
            }
            Note { text: qsTr("Floating puts the pages on panels with gaps and the player in a capsule; Classic fills the window edge to edge.") }

            // The rest only applies to the floating player.
            Column {
                width: column.width
                spacing: 6
                visible: Backend.look !== "classic"

                Label { text: qsTr("Player glass"); topPadding: 14 }
                Row {
                    x: 32
                    spacing: 8
                    Repeater {
                        model: [
                            { glass: "liquid", label: qsTr("Liquid") },
                            { glass: "classic", label: qsTr("Frosted") },
                        ]
                        Pill {
                            required property var modelData
                            label: modelData.label
                            selected: Backend.pillGlass === modelData.glass
                            onClicked: Backend.setPillGlassStyle(modelData.glass)
                        }
                    }
                }

                Label { text: qsTr("In the player"); topPadding: 14 }
                Toggle {
                    label: qsTr("Elapsed and total time")
                    checked: Backend.pillTimes
                    onToggled: Backend.setPillItem("times", !Backend.pillTimes)
                }
                Toggle {
                    label: qsTr("Sleep timer button")
                    checked: Backend.pillSleep
                    onToggled: Backend.setPillItem("sleep", !Backend.pillSleep)
                }
                Toggle {
                    label: qsTr("Mini player button")
                    checked: Backend.pillMini
                    onToggled: Backend.setPillItem("mini", !Backend.pillMini)
                }
                Note { text: qsTr("Shown while the player has room for them next to the seek bar, in this order. A running sleep timer always counts as chosen.") }

                Label { text: qsTr("Volume"); topPadding: 14 }
                Row {
                    x: 32
                    spacing: 8
                    Repeater {
                        model: [
                            { style: "popup", label: qsTr("Over the icon") },
                            { style: "inline", label: qsTr("Next to the icon") },
                        ]
                        Pill {
                            required property var modelData
                            label: modelData.label
                            selected: Backend.pillVolume === modelData.style
                            onClicked: Backend.setPillVolumeStyle(modelData.style)
                        }
                    }
                }
                Note { text: qsTr("Over the icon opens a slider while the pointer is on the speaker. Next to the icon needs room in the player and falls back to over the icon. The wheel over the speaker works either way.") }
            }

            Toggle {
                label: qsTr("Translucent window")
                checked: Backend.translucentWindow
                enabled: root.blurAvailable
                onToggled: Backend.setTranslucent(!Backend.translucentWindow)
            }
            Note {
                text: root.blurAvailable ? qsTr("The desktop shows through, blurred by KWin.")
                    : Qt.platform.os === "windows" ? qsTr("Not available on Windows yet.")
                    : qsTr("Needs KWin's Blur effect, which is off.")
            }

            Label { text: qsTr("Visualizer on the now-playing screen"); topPadding: 14 }
            Row {
                x: 32
                spacing: 8
                Repeater {
                    model: [
                        { style: "galaxy", label: qsTr("Galaxy") },
                        { style: "trapnation", label: qsTr("Trap Nation") },
                        { style: "ncs", label: qsTr("NCS") },
                        { style: "off", label: qsTr("Off") },
                    ]
                    Pill {
                        required property var modelData
                        label: modelData.label
                        selected: Backend.visualizer === modelData.style
                        onClicked: Backend.setVisualizerStyle(modelData.style)
                    }
                }
            }
            Note {
                text: Qt.platform.os === "windows"
                    ? qsTr("Does not hear the music on Windows yet, so it stays still.")
                    : qsTr("Listens to prism's own playback only, and only while the now-playing screen is open.")
            }

            Heading { id: lyricsHeading; text: qsTr("Lyrics") }
            Toggle {
                label: qsTr("Look up lyrics the server does not have on LRCLIB")
                checked: Backend.lrclib
                onToggled: Backend.setLrclibEnabled(!Backend.lrclib)
            }
            Note { text: qsTr("Sends the song's title, artist and album to lrclib.net, only while the lyrics page is open.") }

            // Notifications and the tray speak D-Bus, which Windows lacks.
            Heading { id: desktopHeading; text: qsTr("Desktop") }
            Note {
                visible: Qt.platform.os === "windows"
                text: qsTr("Notifications and the tray icon are not available on Windows yet.")
            }
            Toggle {
                enabled: Qt.platform.os !== "windows"
                label: qsTr("Show a notification when the song changes")
                checked: Backend.notifications
                onToggled: Backend.setNotificationsEnabled(!Backend.notifications)
            }
            Note { text: qsTr("Only while prism is in the background.") }
            Toggle {
                enabled: Qt.platform.os !== "windows"
                label: qsTr("Show an icon in the system tray")
                checked: Backend.trayIcon
                onToggled: Backend.setTrayEnabled(!Backend.trayIcon)
            }
            Note { text: qsTr("A click shows or hides the window, a middle click pauses.") }
            Toggle {
                label: qsTr("Keep playing in the tray when the window closes")
                checked: Backend.closeToTray
                enabled: Backend.trayIcon && Qt.platform.os !== "windows"
                onToggled: Backend.setCloseToTrayEnabled(!Backend.closeToTray)
            }
            Note { text: qsTr("Quit from the tray icon's menu.") }

            Heading { id: keyboardHeading; text: qsTr("Keyboard") }
            Repeater {
                model: [
                    ["Space", qsTr("Play or pause")],
                    ["Ctrl+→  /  Ctrl+←", qsTr("Next or previous song")],
                    ["Shift+→  /  Shift+←", qsTr("5 seconds ahead or back")],
                    ["Ctrl+↑  /  Ctrl+↓", qsTr("Volume up or down")],
                    ["Alt+Shift+B", qsTr("Like the playing song")],
                    ["Ctrl+S  /  Ctrl+R", qsTr("Shuffle, repeat")],
                    ["Alt+Shift+Q", qsTr("Queue")],
                    ["Alt+Shift+N", qsTr("Now playing")],
                    ["Alt+Shift+L", qsTr("Lyrics")],
                    ["Esc", qsTr("Close now playing")],
                    ["Ctrl+L", qsTr("Search")],
                    ["Alt+Shift+S", qsTr("Collapse or expand the sidebar")],
                    ["Alt+Shift+M", qsTr("Mini player")],
                    ["Alt+←  /  Alt+→", qsTr("Back, forward")],
                    ["Ctrl+,", qsTr("Settings")],
                ]
                Item {
                    required property var modelData
                    x: 32
                    width: column.width - 64
                    height: 30
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData[1]
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData[0]
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                }
            }

            Heading { id: aboutHeading; text: qsTr("About") }
            Label { text: qsTr("prism %1").arg(Backend.version) }
            Note {
                text: qsTr("A music player for Subsonic servers. Free software under the GNU GPL, version 3 or later.")
            }
            Text {
                x: 32
                topPadding: 6
                text: "github.com/pxldi/prism"
                color: link.hovered ? Theme.text : Theme.textDim
                font.family: Theme.font
                font.pixelSize: 13
                font.underline: link.hovered
                HoverHandler { id: link; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Qt.openUrlExternally("https://github.com/pxldi/prism") }
            }

            Item { width: 1; height: root.bottomInset + 32 }
        }
    }

    Item {
        anchors.fill: list
        SmoothScroll { flickable: list }
    }

    component Heading: Text {
        x: 32
        topPadding: 28
        bottomPadding: 6
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 20
        font.weight: Font.Bold
    }
    component Label: Text {
        x: 32
        bottomPadding: 4
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 14
        font.weight: Font.Medium
    }
    component Note: Text {
        x: 32
        width: column.width - 64
        topPadding: 2
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }
    component Pill: Rectangle {
        id: pill
        property string label
        property bool selected: false
        signal clicked
        width: pillText.implicitWidth + 28
        height: 34
        radius: 17
        color: selected ? Qt.alpha(root.accent, 0.22)
             : pillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
        border.width: 1
        border.color: selected ? Qt.alpha(root.accent, 0.45) : Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.selected ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }
    // One band of the equalizer: its gain on top, a vertical slider from
    // -12 to +12 dB, its frequency below. It applies when the drag ends;
    // mpv rebuilds its filter chain on every change.
    component EqBand: Item {
        id: band
        required property int index
        property bool dragging: false
        property real dragGain: 0
        readonly property real gain: dragging ? dragGain : (root.eq[index] ?? 0)
        width: bands.width / 10
        height: 172

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: (band.gain > 0 ? "+" : "") + band.gain.toFixed(0)
            color: band.gain === 0 ? Theme.textFaint : Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
        Item {
            id: track
            anchors.horizontalCenter: parent.horizontalCenter
            y: 26
            width: 32
            height: 116
            readonly property real zeroY: height / 2
            readonly property real knobY: (12 - band.gain) / 24 * height
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 4
                height: parent.height
                radius: 2
                color: Qt.rgba(1, 1, 1, 0.12)
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 4
                y: Math.min(track.zeroY, track.knobY)
                height: Math.abs(track.knobY - track.zeroY)
                radius: 2
                color: root.accent
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: track.knobY - height / 2
                width: 16
                height: 16
                radius: 8
                color: "white"
                scale: bandArea.pressed ? 1.15 : (bandArea.containsMouse ? 1.08 : 1)
                Behavior on scale { NumberAnimation { duration: Theme.fast } }
            }
            MouseArea {
                id: bandArea
                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                function gainAt(y) {
                    const v = 12 - (y - 8) / track.height * 24;
                    return Math.max(-12, Math.min(12, Math.round(v)));
                }
                onPressed: mouse => {
                    band.dragGain = gainAt(mouse.y);
                    band.dragging = true;
                }
                onPositionChanged: mouse => { if (pressed) band.dragGain = gainAt(mouse.y); }
                onReleased: {
                    root.setBand(band.index, band.dragGain);
                    band.dragging = false;
                }
                onCanceled: band.dragging = false
                onDoubleClicked: root.setBand(band.index, 0)
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 152
            text: root.eqLabels[band.index]
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: 12
        }
    }
    component Toggle: Item {
        id: toggle
        property string label
        property bool checked: false
        signal toggled
        x: 32
        width: column.width - 64
        height: 36
        opacity: enabled ? 1 : 0.45
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - knobTrack.width - 16
            text: toggle.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 14
            elide: Text.ElideRight
        }
        Rectangle {
            id: knobTrack
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 44; height: 24; radius: 12
            color: toggle.checked ? root.accent : Qt.rgba(1, 1, 1, 0.18)
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Rectangle {
                width: 18; height: 18; radius: 9
                y: 3
                x: toggle.checked ? parent.width - width - 3 : 3
                color: "white"
                Behavior on x { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: toggle.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: toggle.toggled()
        }
    }
}
