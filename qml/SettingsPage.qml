import QtQuick
import dev.pxldi.prism

// Settings: the account, playback, lyrics and the window. Every change
// applies at once and is saved in the state file; the login stays in the
// keyring.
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

            Heading { text: qsTr("Playback") }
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

            Toggle {
                label: qsTr("Autoplay: keep playing similar songs when the queue ends")
                checked: Backend.autoplay
                onToggled: Backend.setAutoplayEnabled(!Backend.autoplay)
            }
            Note { text: qsTr("Songs like the one playing are added from your library, so the music does not stop.") }

            Heading { text: qsTr("Visualizer") }
            Label { text: qsTr("On the now-playing screen") }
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
            Note { text: qsTr("Listens to prism's own playback only, and only while the now-playing screen is open.") }

            Heading { text: qsTr("Lyrics") }
            Toggle {
                label: qsTr("Look up lyrics the server does not have on LRCLIB")
                checked: Backend.lrclib
                onToggled: Backend.setLrclibEnabled(!Backend.lrclib)
            }
            Note { text: qsTr("Sends the song's title, artist and album to lrclib.net, only while the lyrics page is open.") }

            Heading { text: qsTr("Window") }
            Toggle {
                label: qsTr("Show a notification when the song changes")
                checked: Backend.notifications
                onToggled: Backend.setNotificationsEnabled(!Backend.notifications)
            }
            Note { text: qsTr("Only while prism is in the background.") }
            Toggle {
                label: qsTr("Translucent window")
                checked: Backend.translucentWindow
                enabled: root.blurAvailable
                onToggled: Backend.setTranslucent(!Backend.translucentWindow)
            }
            Note {
                text: root.blurAvailable ? qsTr("The desktop shows through, blurred by KWin.")
                                         : qsTr("Needs KWin's Blur effect, which is off.")
            }

            Heading { text: qsTr("Keyboard") }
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

            Heading { text: qsTr("About") }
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
