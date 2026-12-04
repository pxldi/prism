import QtQuick
import dev.pxldi.prism

// "Song info" from a song's menu: what the server knows about the file, and
// for the playing song what mpv decodes (sample rate, channels, ReplayGain
// tags). Rows the server leaves out are not shown.
Item {
    id: root

    required property Item backdrop
    property Item blurSource: null
    property Item tintSource: null
    property string edge: "plain"
    property color accent
    property var coverColors: []

    property bool opened: false
    readonly property var song: JSON.parse(Backend.songInfoJson)

    function show(id) {
        Backend.songInfo(id);
        opened = true;
    }

    // Formatting for the rows.
    function date(iso) {
        return iso ? Qt.formatDate(new Date(iso), "d MMMM yyyy") : "";
    }
    function gain(db) {
        if (db === undefined || db === null || db === "")
            return "";
        return typeof db === "number" ? (db > 0 ? "+" : "") + db.toFixed(2) + " dB" : String(db);
    }
    function channels(n) {
        return !n ? "" : n === 1 ? qsTr("Mono") : n === 2 ? qsTr("Stereo") : qsTr("%1 channels").arg(n);
    }
    readonly property var rows: {
        const s = song;
        if (!s)
            return [];
        const st = s.stream ?? {};
        const rg = s.replayGain ?? {};
        const genres = (s.genres ?? []).map(g => g.name);
        const rate = s.samplingRate || st.sampleRate;
        const list = [
            [qsTr("Track"), [s.discNumber ? qsTr("Disc %1").arg(s.discNumber) : "",
                             s.track ? qsTr("track %1").arg(s.track) : ""].filter(x => x).join(", ")],
            [qsTr("Year"), s.year ?? ""],
            [qsTr("Length"), s.duration ? Icons.duration(s.duration) : ""],
            [qsTr("Genres"), genres.length > 6 ? genres.slice(0, 6).join(", ") + qsTr(" and %n more", "", genres.length - 6)
                                               : genres.join(", ")],
            [qsTr("Format"), [(s.suffix ?? "").toUpperCase(), s.contentType ? "(" + s.contentType + ")" : ""].filter(x => x).join(" ")],
            [qsTr("Bitrate"), s.bitRate ? qsTr("%1 kbps").arg(s.bitRate) : ""],
            [qsTr("Sample rate"), rate ? qsTr("%1 kHz").arg(Number((rate / 1000).toFixed(1))) : ""],
            [qsTr("Bit depth"), s.bitDepth ? qsTr("%1-bit").arg(s.bitDepth) : ""],
            [qsTr("Channels"), channels(s.channelCount || st.channels)],
            [qsTr("Decoder"), st.codec ?? ""],
            [qsTr("Size"), s.size ? qsTr("%1 MB").arg((s.size / 1048576).toFixed(1)) : ""],
            [qsTr("Track gain"), gain(rg.trackGain ?? st.trackGain)],
            [qsTr("Track peak"), rg.trackPeak ?? st.trackPeak ?? ""],
            [qsTr("Album gain"), gain(rg.albumGain ?? st.albumGain)],
            [qsTr("Album peak"), rg.albumPeak ?? st.albumPeak ?? ""],
            [qsTr("Plays"), s.playCount ?? ""],
            [qsTr("Last played"), date(s.played)],
            [qsTr("Added"), date(s.created)],
            [qsTr("Liked"), date(s.starred)],
            // Aurral's path is the song's id; only a real path is worth a row.
            [qsTr("Path"), s.path && s.path !== s.id ? s.path : ""],
            [qsTr("MusicBrainz"), s.musicBrainzId ?? ""],
        ];
        return list.filter(r => r[1] !== "" && r[1] !== undefined && r[1] !== null);
    }

    visible: opened || dim.opacity > 0

    Shortcut { sequences: ["Escape", "Return", "Enter"]; enabled: root.opened; onActivated: root.opened = false }

    Rectangle {
        id: dim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: root.opened ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        HoverHandler { enabled: root.opened; blocking: true }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.opened = false
            onWheel: wheel => wheel.accepted = true
        }
    }

    GlassPanel {
        id: panel
        backdrop: root.backdrop
        blurSource: root.blurSource
        tintSource: root.tintSource
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        fill: Qt.rgba(0.06, 0.06, 0.09, 0.82)
        radius: 20
        blocking: true
        width: 500
        height: Math.min(root.height - 48, column.implicitHeight + 48)
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        opacity: dim.opacity
        scale: root.opened ? 1 : 0.97
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }
        Behavior on height { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Flickable {
            anchors.fill: parent
            anchors.margins: 24
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Column {
                id: column
                width: parent.width
                spacing: 16

                Row {
                    spacing: 16
                    Image {
                        width: 72; height: 72
                        source: {
                            void Backend.coversVersion;
                            return Backend.coverUrl(root.song?.coverArt ?? "", 144, 10);
                        }
                        sourceSize: Qt.size(144, 144)
                        asynchronous: true
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: column.width - 88
                        spacing: 4
                        Text {
                            width: parent.width
                            text: root.song?.title ?? qsTr("Loading…")
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 20
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: [root.song?.artist, root.song?.album].filter(x => x).join(" • ")
                            color: Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: 14
                            elide: Text.ElideRight
                        }
                    }
                }

                Column {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: root.rows
                        Row {
                            required property var modelData
                            width: column.width
                            spacing: 12
                            Text {
                                width: 110
                                text: modelData[0]
                                color: Theme.textDim
                                font.family: Theme.font
                                font.pixelSize: 14
                            }
                            // Selectable, so a path or id can be copied.
                            TextEdit {
                                width: parent.width - 122
                                text: String(modelData[1])
                                readOnly: true
                                selectByMouse: true
                                wrapMode: TextEdit.Wrap
                                color: Theme.text
                                selectionColor: Qt.alpha(root.accent, 0.5)
                                font.family: Theme.font
                                font.pixelSize: 14
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    width: closeText.implicitWidth + 36
                    height: 40
                    radius: 20
                    color: closeArea.containsMouse ? Theme.hover : "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.2)
                    Text {
                        id: closeText
                        anchors.centerIn: parent
                        text: qsTr("Close")
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }
                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.opened = false
                    }
                }
            }
        }
    }
}
