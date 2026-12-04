import QtQuick
import QtQuick.Window
import QtQuick.Effects
import dev.pxldi.prism

// The now-playing screen that the player bar grows into. Left: the cover,
// the song and its controls. Right: a panel with the lyrics, what comes
// next and the artist. Main draws the cover itself, on top, so it can fly
// there from the bar; this item only keeps its place free (coverX/Y/Size).
Item {
    id: root

    property color accent
    // "lyrics", "next" or "artist"; Main keeps it.
    property string tab: "lyrics"
    signal chooseTab(string tab)
    signal close
    // Open and on screen: the visualizer runs.
    property bool live: false
    property var colors: []
    readonly property alias viz: visualizer

    readonly property var now: JSON.parse(Backend.nowJson)
    readonly property var bio: JSON.parse(Backend.nowBio)
    readonly property var queue: JSON.parse(Backend.queueJson)
    readonly property var upNext: Backend.queueIndex >= 0 ? queue.slice(Backend.queueIndex + 1) : queue

    // Layout. The panel takes about a third, the cover the space the left
    // column leaves after the song's details and controls.
    readonly property int pad: 36
    readonly property int headroom: 64
    readonly property int panelWidth: Math.round(Math.max(340, Math.min(520, width * 0.36)))
    readonly property int leftWidth: width - panelWidth - pad * 3
    readonly property int infoHeight: 236
    readonly property real coverSize: Math.max(160, Math.min(leftWidth - 80, height - headroom - infoHeight - pad - 28, 560))
    readonly property real infoWidth: Math.min(leftWidth, Math.max(coverSize, 440))
    readonly property real coverX: pad + (leftWidth - coverSize) / 2
    readonly property real coverY: Math.max(headroom, (height - coverSize - 28 - infoHeight) / 2)

    // Where Main draws the cover in each visualizer style: Trap Nation
    // wants a round one in the middle of its shape, NCS shows its ring
    // and sphere in the cover's place.
    readonly property string style: Backend.visualizer
    readonly property real coverScale: style === "trapnation" ? 0.74 * (1 + 0.06 * visualizer.lowPeak) : style === "galaxy" ? 0.5 * (1 + 0.04 * visualizer.kick) : 1
    readonly property real coverRadius: style === "trapnation" ? coverSize * coverScale / 2 : style === "galaxy" ? 10 : 16
    readonly property real coverOpacity: style === "ncs" ? 0 : 1
    readonly property real shakeX: style === "trapnation" ? visualizer.shakeX : 0
    readonly property real shakeY: style === "trapnation" ? visualizer.shakeY : 0

    Visualizer {
        id: visualizer
        anchors.fill: parent
        style: root.style
        live: root.live
        center: Qt.point(root.coverX + root.coverSize / 2, root.coverY + root.coverSize / 2)
        coverSize: root.coverSize
        fadeX: panel.x
        colors: root.colors
        accent: root.accent
    }

    // The song's place in the panel's lists and the bio are fetched only
    // while they are shown.
    onVisibleChanged: if (visible && tab === "artist") Backend.fetchNowBio()
    onTabChanged: if (visible && tab === "artist") Backend.fetchNowBio()
    onNowChanged: if (visible && tab === "artist") Backend.fetchNowBio()

    // Close button and a strip to move the window by.
    IconButton {
        id: collapse
        x: 16
        y: 14
        width: 36
        height: 36
        icon: Icons.collapse
        iconSize: 24
        onClicked: root.close()
    }
    Item {
        x: collapse.x + collapse.width + 8
        width: panel.x - x - 8
        height: root.headroom - 8
        DragHandler {
            target: null
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active) root.Window.window.startSystemMove()
        }
    }

    // The song, under the cover.
    Column {
        id: info
        x: root.pad + (root.leftWidth - root.infoWidth) / 2
        y: root.coverY + root.coverSize + 28
        width: root.infoWidth
        spacing: 0

        Item {
            width: parent.width
            height: titleText.height
            Text {
                id: titleText
                anchors.left: parent.left
                anchors.right: heart.left
                anchors.rightMargin: 12
                text: root.now?.title ?? qsTr("Nothing playing")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 30
                font.weight: Font.Black
                font.letterSpacing: -0.4
                elide: Text.ElideRight
            }
            LikeButton {
                id: heart
                anchors.right: parent.right
                anchors.verticalCenter: titleText.verticalCenter
                width: 38
                height: 38
                iconSize: 22
                track: root.now
                accent: root.accent
            }
        }
        ArtistLinks {
            width: Math.min(implicitWidth, parent.width)
            topPadding: 2
            credit: root.now?.artist ?? ""
            artistId: root.now?.artistId ?? ""
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 17
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        LinkText {
            width: Math.min(implicitWidth, parent.width)
            topPadding: 2
            text: root.now?.album ?? ""
            enabled: !!root.now?.albumId
            onActivated: {
                root.close();
                Backend.openAlbum(root.now.albumId);
            }
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: 14
            elide: Text.ElideRight
        }

        // Progress, with the times under its ends.
        Item { width: 1; height: 22 }
        LineSlider {
            id: progress
            width: parent.width
            thickness: 5
            accent: root.accent
            property bool seeking: false
            property real seekValue: 0
            readonly property real length: Backend.duration > 0 ? Backend.duration : (root.now?.duration ?? 0)
            value: seeking ? seekValue : (length > 0 ? Math.min(1, Backend.position / length) : 0)
            onMoved: v => {
                seeking = true;
                seekValue = v;
            }
            onReleased: {
                Backend.seek(seekValue);
                seeking = false;
            }
        }
        Item {
            width: parent.width
            height: 20
            Text {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                text: Icons.duration(progress.length * progress.value)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                text: Icons.duration(progress.length)
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }

        // Transport, centered, and volume.
        Item { width: 1; height: 14 }
        Item {
            width: parent.width
            height: 64
            Row {
                anchors.centerIn: parent
                spacing: 22
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.shuffle
                    iconSize: 21
                    active: Backend.shuffle
                    activeColor: root.accent
                    showDot: true
                    onClicked: Backend.toggleShuffle()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.prev
                    iconSize: 28
                    width: 44
                    height: 44
                    onClicked: Backend.previous()
                }
                IconButton {
                    width: 64
                    height: 64
                    icon: Backend.playing ? Icons.pause : Icons.play
                    iconSize: 30
                    color: "#0b0b10"
                    hoverColor: "#0b0b10"
                    background: Theme.text
                    hoverBackground: "white"
                    hoverScale: 1.06
                    onClicked: Backend.togglePause()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Icons.next
                    iconSize: 28
                    width: 44
                    height: 44
                    onClicked: Backend.next()
                }
                IconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: Backend.repeat === "one" ? Icons.repeatOne : Icons.repeat
                    iconSize: 21
                    active: Backend.repeat !== "off"
                    activeColor: root.accent
                    showDot: true
                    onClicked: Backend.cycleRepeat()
                }
            }
        }
        Item { width: 1; height: 10 }
        Item {
            width: parent.width
            height: 28
            Row {
                anchors.centerIn: parent
                spacing: 8
                SvgIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    size: 18
                    path: Icons.volume
                    color: Theme.textDim
                }
                LineSlider {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 160
                    value: Backend.volume
                    accent: root.accent
                    onMoved: v => Backend.setOutputVolume(v)
                }
            }
        }
    }

    Rectangle {
        id: bodyMask
        width: body.width
        height: body.height
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 24 / Math.max(1, bodyMask.height); color: "white" }
            GradientStop { position: 1 - 48 / Math.max(1, bodyMask.height); color: "white" }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    // The panel on the right: lyrics, up next, artist.
    Rectangle {
        id: panel
        x: root.pad * 2 + root.leftWidth
        y: root.headroom
        width: root.panelWidth
        height: root.height - root.headroom - root.pad + 12
        radius: 18
        color: Qt.rgba(0, 0, 0, 0.22)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)

        // Tabs: a segmented control.
        Rectangle {
            id: tabs
            x: 16
            y: 16
            width: parent.width - 32
            height: 38
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.06)

            readonly property var names: [["lyrics", qsTr("Lyrics")], ["next", qsTr("Up next")], ["artist", qsTr("Artist")]]
            readonly property int chosen: Math.max(0, names.findIndex(n => n[0] === root.tab))

            Rectangle {
                x: 3 + tabs.chosen * (tabs.width - 6) / 3
                y: 3
                width: (tabs.width - 6) / 3
                height: tabs.height - 6
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.14)
                Behavior on x { NumberAnimation { duration: Theme.medium; easing.type: Easing.OutCubic } }
            }
            Row {
                x: 3
                y: 3
                Repeater {
                    model: tabs.names
                    Item {
                        required property var modelData
                        required property int index
                        width: (tabs.width - 6) / 3
                        height: tabs.height - 6
                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData[1]
                            color: index === tabs.chosen ? Theme.text : Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.Medium
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.chooseTab(parent.modelData[0]) }
                    }
                }
            }
        }

        Item {
            id: body
            anchors.fill: parent
            anchors.topMargin: tabs.y + tabs.height + 4
            clip: true
            // The lists fade out at both ends instead of being cut off.
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: bodyMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            LyricsView {
                anchors.fill: parent
                visible: root.visible && root.tab === "lyrics"
                margin: 24
                topPadding: 20
                bottomPadding: 40
                fontSize: Math.round(Math.max(22, Math.min(30, root.panelWidth / 17)))
            }

            ListView {
                id: nextList
                anchors.fill: parent
                anchors.topMargin: 8
                visible: root.tab === "next"
                interactive: false
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.upNext
                header: Text {
                    x: 24
                    width: nextList.width - 48
                    topPadding: 12
                    bottomPadding: 12
                    visible: root.upNext.length === 0
                    height: visible ? implicitHeight : 0
                    text: qsTr("Nothing comes after this song.")
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 15
                    wrapMode: Text.WordWrap
                }
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property int queueIndex: Backend.queueIndex + 1 + index
                    width: nextList.width
                    height: 58

                    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Backend.playQueueIndex(row.queueIndex) }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: point => Menus.open("song", {
                            id: row.modelData.id, name: row.modelData.title, artistId: row.modelData.artistId,
                            albumId: row.modelData.albumId, starred: row.modelData.starred, queueIndex: row.queueIndex
                        }, row, point.position.x, point.position.y)
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        radius: 8
                        color: rowHover.hovered ? Theme.hover : "transparent"
                    }
                    Image {
                        id: thumb
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 42
                        source: {
                            void Backend.coversVersion;
                            return Backend.coverUrl(row.modelData.coverId ?? "", 84, 12);
                        }
                        sourceSize: Qt.size(84, 84)
                        asynchronous: true
                        mipmap: true
                    }
                    Column {
                        anchors.left: thumb.right
                        anchors.leftMargin: 12
                        anchors.right: length.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: row.modelData.title ?? ""
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: row.modelData.artist ?? ""
                            color: Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        id: length
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: Icons.duration(row.modelData.duration ?? 0)
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.features: { "tnum": 1 }
                    }
                }
                footer: Item { width: 1; height: 24 }
            }
            Item {
                anchors.fill: nextList
                visible: nextList.visible
                SmoothScroll { flickable: nextList }
            }

            Flickable {
                id: artistPane
                anchors.fill: parent
                visible: root.tab === "artist"
                interactive: false
                clip: true
                contentHeight: artistColumn.height
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: artistColumn
                    x: 24
                    width: artistPane.width - 48
                    topPadding: 16
                    bottomPadding: 32
                    spacing: 10
                    LinkText {
                        width: Math.min(implicitWidth, parent.width)
                        text: root.now?.artist ?? ""
                        enabled: !!root.now?.artistId
                        onActivated: {
                            root.close();
                            Backend.openArtist(root.now.artistId);
                        }
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: (root.bio?.bio ?? "") !== "" ? root.bio.bio
                            : root.bio ? qsTr("Your server knows nothing about this artist yet.") : ""
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 15
                        lineHeight: 1.3
                        wrapMode: Text.WordWrap
                    }
                }
            }
            Item {
                anchors.fill: artistPane
                visible: artistPane.visible
                SmoothScroll { flickable: artistPane }
            }
        }
    }
}
