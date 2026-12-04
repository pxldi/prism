import QtQuick
import dev.pxldi.prism

// The right-click menu: a glass panel with the actions for a song, album,
// playlist, artist or the liked songs, and a second panel listing the
// playlists for "Add to playlist". A press elsewhere, a scroll or Escape
// closes it.
Item {
    id: root

    required property Item backdrop
    property Item blurSource: null
    property Item tintSource: null
    property string edge: "plain"
    property color accent
    property var coverColors: []
    property var library: []
    signal openPage(string kind, string id)
    signal renamePlaylist(string id)
    signal deletePlaylist(var item)
    // The page on screen is about to reload with an edit; it keeps its
    // scroll position.
    signal pageEdited
    signal songInfo(string id)

    property bool opened: false
    property string kind
    property var item: ({})
    property var entries: []
    property bool subOpen: false
    property real subY: 0

    readonly property int rowHeight: 38
    readonly property int lineHeight: 9
    // Only your own playlists take songs.
    readonly property var playlists: [{ id: "", name: qsTr("New playlist"), create: true }].concat(
        library.filter(i => i.kind === "playlist" && i.id !== item.id && i.by === Backend.username))
    readonly property bool ownPlaylist: kind === "playlist"
        && (item.by === Backend.username || item.owner === Backend.username)
    // Menus need to be read at a glance, so the glass is darker than the
    // panels'.
    readonly property color fill: Qt.rgba(0.06, 0.06, 0.09, 0.74)

    visible: opened || panel.opacity > 0

    function isLiked() {
        const changes = JSON.parse(Backend.starChanges);
        if (item.id in changes)
            return changes[item.id];
        return kind === "song" ? !!item.starred : library.some(i => i.id === item.id);
    }

    // Groups of entries; a line separates groups that are not empty.
    function build() {
        const k = kind, it = item;
        const entry = (label, icon, run, more) => Object.assign({ label: label, icon: icon, run: run }, more ?? {});
        if (k === "sleep")
            return sleepEntries(entry);
        if (k === "songs")
            return songsEntries(entry);
        const play = [];
        if (k !== "song")
            play.push(entry(k === "genre" ? qsTr("Play a mix") : qsTr("Play"), Icons.play, () => Backend.playItem(k, it.id)));
        play.push(entry(qsTr("Play next"), Icons.playNext, () => Backend.queueItem(k, it.id, true)));
        if (k === "song" || k === "artist")
            play.push(entry(qsTr("Start radio"), Icons.radio, () => Backend.startRadio(k, it.id)));
        play.push(entry(qsTr("Add to queue"), Icons.queue, () => Backend.queueItem(k, it.id, false)));

        const keep = [];
        if (k === "song" || k === "album" || k === "playlist")
            keep.push(entry(qsTr("Add to playlist"), Icons.plus, null, { sub: true }));
        if (k === "song" || k === "album" || k === "artist") {
            const liked = isLiked();
            const label = k === "song" ? (liked ? qsTr("Remove from Liked Songs") : qsTr("Save to Liked Songs"))
                                       : (liked ? qsTr("Remove from library") : qsTr("Save to library"));
            keep.push(entry(label, liked ? Icons.heart : Icons.heartOutline,
                            () => Backend.setStar(k, it.id, !liked), { active: liked }));
        }

        if (k === "song" && it.queueIndex > 0)
            keep.push(entry(qsTr("Remove from queue"), Icons.close, () => Backend.removeFromQueue(it.queueIndex)));
        if (k === "song" && it.playlistId)
            keep.push(entry(qsTr("Remove from this playlist"), Icons.close, () => {
                root.pageEdited();
                Backend.removeFromPlaylist(it.playlistId, it.index);
            }));

        const edit = [];
        if (ownPlaylist) {
            edit.push(entry(qsTr("Rename"), Icons.edit, () => root.renamePlaylist(it.id)));
            edit.push(entry(qsTr("Delete"), Icons.trash, () => root.deletePlaylist(it)));
        }

        const go = [];
        if (k !== "artist" && it.artistId)
            go.push(entry(qsTr("Go to artist"), Icons.person, () => root.openPage("artist", it.artistId)));
        if (k === "song" && it.albumId)
            go.push(entry(qsTr("Go to album"), Icons.disc, () => root.openPage("album", it.albumId)));
        if (k === "song")
            go.push(entry(qsTr("Song info"), Icons.info, () => root.songInfo(it.id)));

        const out = [];
        for (const group of [play, keep, edit, go]) {
            if (group.length === 0)
                continue;
            if (out.length > 0)
                out.push({ separator: true });
            out.push(...group);
        }
        return out;
    }

    // Several songs picked on a page; `item.id` holds their ids as JSON.
    function songsEntries(entry) {
        const it = item;
        const liked = !!it.liked;
        return [
            entry(qsTr("Play %1 songs").arg(it.count), Icons.play, () => Backend.playItem("songs", it.id)),
            entry(qsTr("Play next"), Icons.playNext, () => Backend.queueItem("songs", it.id, true)),
            entry(qsTr("Add to queue"), Icons.queue, () => Backend.queueItem("songs", it.id, false)),
            { separator: true },
            entry(qsTr("Add to playlist"), Icons.plus, null, { sub: true }),
            entry(liked ? qsTr("Remove from Liked Songs") : qsTr("Save to Liked Songs"),
                  liked ? Icons.heart : Icons.heartOutline,
                  () => JSON.parse(it.id).forEach(id => Backend.setStar("song", id, !liked)), { active: liked }),
        ];
    }

    // The sleep timer's choices, from the moon button in the player.
    function sleepEntries(entry) {
        const out = [];
        if (SleepTimer.running) {
            const status = SleepTimer.mode === "song" ? qsTr("Turn off (after this song)")
                         : qsTr("Turn off (%1 min left)").arg(Math.max(1, Math.ceil(SleepTimer.remaining / 60)));
            out.push(entry(status, Icons.close, () => SleepTimer.stop(), { active: true }));
            out.push({ separator: true });
        }
        for (const m of [15, 30, 45, 60, 90])
            out.push(entry(qsTr("Stop in %1 minutes").arg(m), Icons.moon, () => SleepTimer.start(m)));
        out.push(entry(qsTr("Stop after this song"), Icons.moon, () => SleepTimer.atSongEnd()));
        return out;
    }

    function show(kind, item, at) {
        root.kind = kind;
        root.item = item;
        entries = build();
        subOpen = false;
        const h = entries.reduce((s, e) => s + (e.separator ? lineHeight : rowHeight), 0) + 12;
        panel.x = Math.max(8, Math.min(at.x, width - panel.width - 8));
        panel.y = at.y + h > height - 8 ? Math.max(8, at.y - h) : at.y;
        opened = true;
    }

    function close() {
        opened = false;
        subOpen = false;
    }

    function choose(e) {
        if (e.sub) {
            subOpen = !subOpen;
            return;
        }
        close();
        e.run();
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.close()
    }

    // Everything outside the menu: a press or a scroll closes it and goes no
    // further, so a right-click elsewhere does not open a second menu.
    HoverHandler { enabled: root.opened; blocking: true }
    MouseArea {
        anchors.fill: parent
        enabled: root.opened
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
        onWheel: wheel => { root.close(); wheel.accepted = true; }
    }

    GlassPanel {
        id: panel
        backdrop: root.backdrop
        blurSource: root.blurSource
        tintSource: root.tintSource
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        fill: root.fill
        radius: 14
        blocking: true
        width: 268
        height: column.implicitHeight + 12
        opacity: root.opened ? 1 : 0
        scale: root.opened ? 1 : 0.97
        transformOrigin: Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

        // Presses on the padding stay in the menu.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Column {
            id: column
            x: 6; y: 6
            width: parent.width - 12

            Repeater {
                model: root.entries
                Item {
                    id: row
                    required property var modelData
                    width: column.width
                    height: modelData.separator ? root.lineHeight : root.rowHeight

                    Rectangle {
                        visible: row.modelData.separator === true
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        width: parent.width - 20
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.1)
                    }

                    Rectangle {
                        visible: !row.modelData.separator
                        anchors.fill: parent
                        radius: 8
                        color: area.pressed ? Theme.pressed
                             : area.containsMouse || (row.modelData.sub && root.subOpen) ? Theme.hover : "transparent"
                    }
                    SvgIcon {
                        visible: !row.modelData.separator
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        size: 18
                        path: row.modelData.icon ?? ""
                        color: row.modelData.active ? root.accent : Theme.textDim
                    }
                    Text {
                        visible: !row.modelData.separator
                        x: 40
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 30
                        text: row.modelData.label ?? ""
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    SvgIcon {
                        visible: row.modelData.sub === true
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        size: 16
                        path: Icons.forward
                        color: Theme.textDim
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        enabled: !row.modelData.separator
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        // The playlists open on hover, like any desktop
                        // submenu; other rows close them.
                        onContainsMouseChanged: {
                            if (!containsMouse)
                                return;
                            root.subOpen = row.modelData.sub === true;
                            if (root.subOpen)
                                root.subY = row.mapToItem(root, 0, 0).y;
                        }
                        onClicked: root.choose(row.modelData)
                    }
                }
            }
        }
    }

    // "Add to playlist": the playlists, beside the menu (left of it when
    // the right side has no room).
    GlassPanel {
        id: sub
        backdrop: root.backdrop
        blurSource: root.blurSource
        tintSource: root.tintSource
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        fill: root.fill
        radius: 14
        blocking: true
        width: 236
        height: Math.min(list.contentHeight, 360) + 12
        x: panel.x + panel.width + width + 4 < root.width ? panel.x + panel.width + 4 : panel.x - width - 4
        y: Math.max(8, Math.min(root.subY - 6, root.height - height - 8))
        visible: opacity > 0
        opacity: root.opened && root.subOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        ListView {
            id: list
            x: 6; y: 6
            width: parent.width - 12
            height: parent.height - 12
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.playlists
            delegate: Item {
                id: pl
                required property var modelData
                width: ListView.view.width
                height: root.rowHeight
                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: plArea.pressed ? Theme.pressed : plArea.containsMouse ? Theme.hover : "transparent"
                }
                SvgIcon {
                    visible: pl.modelData.create === true
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    size: 18
                    path: Icons.plus
                    color: Theme.textDim
                }
                Text {
                    x: pl.modelData.create ? 40 : 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 12
                    text: pl.modelData.name
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: plArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const k = root.kind, it = root.item;
                        root.close();
                        if (pl.modelData.create)
                            Backend.createPlaylist(k === "songs" ? "" : (it.name ?? ""), k, it.id);
                        else
                            Backend.addToPlaylist(pl.modelData.id, k, it.id);
                    }
                }
            }
        }
    }
}
