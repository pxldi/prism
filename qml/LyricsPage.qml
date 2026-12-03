import QtQuick
import dev.pxldi.prism

// The playing song's lyrics. Synced lyrics light up line by line and the
// view follows them; a click on a line jumps there. Lyrics are looked up
// only while this page is open.
Item {
    id: root

    property int topInset: 0
    property int bottomInset: 0
    property color accent
    readonly property alias flickable: list

    readonly property var now: JSON.parse(Backend.nowJson)
    readonly property var lyrics: JSON.parse(Backend.lyricsJson)
    readonly property bool ready: !!lyrics && !!now && lyrics.id === now.id && !lyrics.loading
    readonly property var lines: ready ? lyrics.lines : []
    readonly property bool synced: ready && lyrics.synced
    // The line being sung: the last one that has started.
    readonly property int current: {
        if (!synced)
            return -1;
        const ms = Backend.position * 1000 + 150;
        let found = -1;
        for (let i = 0; i < lines.length && lines[i].ms <= ms; i++)
            found = i;
        return found;
    }

    function fetch() {
        if (visible && now)
            Backend.fetchLyrics();
    }
    onVisibleChanged: fetch()
    onNowChanged: fetch()

    // Following the song: the current line sits a third down the page.
    // Scrolling by hand pauses that for a few seconds.
    property real handScrolled: 0
    property bool steering: false
    onCurrentChanged: follow()
    function follow() {
        if (current < 0 || Date.now() - handScrolled < 4000)
            return;
        const item = list.itemAtIndex(current);
        if (!item)
            return list.positionViewAtIndex(current, ListView.Center);
        const target = Math.max(list.originY, Math.min(item.y - list.height * 0.32,
                                                       list.originY + list.contentHeight - list.height));
        steering = true;
        glide.to = target;
        glide.restart();
    }
    NumberAnimation {
        id: glide
        target: list
        property: "contentY"
        duration: 420
        easing.type: Easing.OutCubic
        onStopped: root.steering = false
    }

    ListView {
        id: list
        anchors.fill: parent
        interactive: false
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.lines
        onContentYChanged: if (!root.steering) root.handScrolled = Date.now()

        header: Column {
            width: list.width
            topPadding: root.topInset + 40
            bottomPadding: 28
            Text {
                x: 48
                width: parent.width - 96
                text: root.now?.title ?? ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            Text {
                x: 48
                width: parent.width - 96
                text: root.now?.artist ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
                elide: Text.ElideRight
            }
            Text {
                x: 48
                topPadding: 40
                width: parent.width - 96
                visible: root.lines.length === 0
                text: !root.now ? qsTr("Play something to see its lyrics.")
                    : !root.ready ? qsTr("Looking for lyrics…")
                    : qsTr("No lyrics for this song.")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 26
                font.weight: Font.Bold
                wrapMode: Text.WordWrap
            }
        }

        delegate: Text {
            id: line
            required property var modelData
            required property int index
            readonly property bool sung: root.synced && index < root.current
            readonly property bool active: index === root.current
            x: 48
            width: list.width - 96
            topPadding: 7
            bottomPadding: 7
            text: modelData.text === "" ? "♪" : modelData.text
            color: !root.synced || active ? Theme.text : sung ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(1, 1, 1, 0.3)
            Behavior on color { ColorAnimation { duration: 220 } }
            font.family: Theme.font
            font.pixelSize: root.synced ? 30 : 24
            font.weight: Font.Black
            font.letterSpacing: -0.4
            wrapMode: Text.WordWrap
            lineHeight: 1.1
            HoverHandler {
                enabled: root.synced
                cursorShape: Qt.PointingHandCursor
            }
            TapHandler {
                enabled: root.synced && Backend.duration > 0
                onTapped: {
                    root.handScrolled = 0;
                    Backend.seek(line.modelData.ms / 1000 / Backend.duration);
                }
            }
        }

        footer: Text {
            x: 48
            width: list.width - 96
            topPadding: 32
            bottomPadding: root.bottomInset + 48
            visible: root.lines.length > 0
            text: root.lyrics?.source === "lrclib" ? qsTr("Lyrics from LRCLIB") : qsTr("Lyrics from your server")
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: 13
        }
    }

    Item {
        anchors.fill: list
        SmoothScroll { flickable: list }
    }
}
