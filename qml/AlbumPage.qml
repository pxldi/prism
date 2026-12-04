import QtQuick
import QtQuick.Effects
import dev.pxldi.prism

// A page of songs: an album, or the liked songs. A ListView, so only the
// rows on screen exist; the header (cover, title, play button, column
// titles) is the list's header item.
//
// ListView puts its header above y = 0, so the content starts at `originY`.
// `scrollY` is the offset from the top of the page, which is what the rest
// of the window works with.
ListView {
    id: root

    property var album: null
    property color accent
    property int bottomInset: 0
    // The big play button hands over to the top bar's button: Main shrinks
    // it while it nears the bar and hides it once the bar has taken over.
    property real playScale: 1
    property real playOpacity: 1
    readonly property real headerHeight: 360
    readonly property real actionsHeight: 96
    readonly property real playCenterY: headerHeight + actionsHeight / 2
    readonly property real playSize: 58
    readonly property bool liked: album?.kind === "liked"
    // Songs from different albums (liked songs, a playlist): rows show
    // cover and album.
    readonly property bool artist: album?.kind === "artist"
    // A genre: a random mix of its songs, then its albums.
    readonly property bool genre: album?.kind === "genre"
    readonly property bool mixed: liked || artist || genre || album?.kind === "playlist"
    // A genre's mix shows ten rows until "See all"; play takes all of it.
    property bool expanded: false
    readonly property int rowLimit: genre && !expanded ? 10 : -1
    // Its albums come 60 at a time.
    property int genreCards: 60
    readonly property bool coverReady: liked || (headerItem?.coverReady ?? false)
    // Playback state of this page, for the play button and the rows.
    readonly property bool queued: album !== null && Backend.queueSource === album.id
    readonly property string nowId: JSON.parse(Backend.nowJson)?.id ?? ""

    readonly property real scrollY: contentY - originY
    readonly property real maxScrollY: Math.max(0, contentHeight - height)
    // Your own playlists can be renamed by clicking the title.
    readonly property bool canRename: album?.kind === "playlist" && album?.owner === Backend.username
    property bool renaming: false
    function commitRename(name) {
        renaming = false;
        const n = name.trim();
        if (n !== "" && n !== album.name)
            Backend.renamePlaylist(album.id, n);
    }

    // The header's back and forward arrows; Main keeps the history.
    property bool canGoBack: false
    property bool canGoForward: false
    signal goBack
    signal goForward

    function scrollTo(y) {
        contentY = originY + Math.max(0, Math.min(maxScrollY, y));
    }

    // Liked Songs and playlists can be sorted by a column and filtered by
    // text. An empty sortKey keeps the page's own order. Each song keeps
    // its place in that order as `pos`, which playback and "Remove from
    // this playlist" go by.
    readonly property bool sortable: liked || album?.kind === "playlist"
    property string sortKey: ""
    property bool sortDesc: false
    property string filter: ""
    property bool filterOpen: false
    property string sortedFor: ""
    onAlbumChanged: {
        renaming = false;
        expanded = false;
        genreCards = 60;
        if ((album?.id ?? "") === sortedFor)
            return;
        sortedFor = album?.id ?? "";
        sortKey = "";
        sortDesc = false;
        filter = "";
        filterOpen = false;
    }
    // A column click sorts up, the second down, the third back to the
    // page's order.
    function cycleSort(key) {
        if (sortKey !== key) {
            sortKey = key;
            sortDesc = false;
        } else if (!sortDesc) {
            sortDesc = true;
        } else {
            sortKey = "";
            sortDesc = false;
        }
    }
    readonly property bool reordered: sortKey !== "" || filter.trim() !== ""
    readonly property var tracks: {
        const list = (album?.tracks ?? []).map((t, i) => Object.assign({ pos: i }, t));
        if (!sortable || !reordered)
            return list;
        const f = filter.trim().toLowerCase();
        let out = f === "" ? list
            : list.filter(t => [t.title, t.artist, t.album].some(x => (x ?? "").toLowerCase().includes(f)));
        if (sortKey !== "") {
            const key = t => sortKey === "duration" ? t.duration
                : sortKey === "added" ? (t.added ?? "") : (t[sortKey] ?? "").toLowerCase();
            out = out.slice().sort((a, b) => {
                const x = key(a), y = key(b);
                return (x < y ? -1 : x > y ? 1 : 0) * (sortDesc ? -1 : 1);
            });
        }
        return out;
    }
    // Songs picked with a click, Ctrl+click (one more) or Shift+click (a
    // range), as rows of `tracks`. Ctrl+A picks all, Esc none. The menu
    // and a drag act on all of them.
    property var picked: []
    property int pickAnchor: -1
    readonly property var pickedIds: picked.map(i => tracks[i]?.id).filter(id => !!id)
    // Main turns the keys off while something covers the page.
    property bool keysEnabled: true
    onTracksChanged: {
        picked = [];
        pickAnchor = -1;
    }
    function pick(i, modifiers) {
        if (i < 0 || i >= tracks.length)
            return;
        const byNumber = (a, b) => a - b;
        if ((modifiers & Qt.ShiftModifier) && pickAnchor >= 0) {
            const range = [];
            for (let k = Math.min(pickAnchor, i); k <= Math.min(Math.max(pickAnchor, i), tracks.length - 1); k++)
                range.push(k);
            picked = (modifiers & Qt.ControlModifier) ? Array.from(new Set(picked.concat(range))).sort(byNumber) : range;
        } else if (modifiers & Qt.ControlModifier) {
            picked = picked.includes(i) ? picked.filter(k => k !== i) : picked.concat([i]).sort(byNumber);
            pickAnchor = i;
        } else {
            picked = [i];
            pickAnchor = i;
        }
    }
    // Whether every picked song is liked, so the menu offers to unlike.
    function pickedLiked() {
        const changes = JSON.parse(Backend.starChanges);
        return picked.length > 0 && picked.every(i => {
            const t = tracks[i];
            return t.id in changes ? changes[t.id] : !!t.starred;
        });
    }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: root.visible && root.keysEnabled && !root.renaming && !root.filterOpen && root.tracks.length > 0
        onActivated: root.picked = root.tracks.map((t, i) => i).slice(0, root.count)
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.visible && root.keysEnabled && root.picked.length > 0
        onActivated: root.picked = []
    }

    // Plays what is shown, in the order shown.
    function playFrom(i) {
        if (reordered)
            Backend.playPageOrder(JSON.stringify(tracks.map(t => t.pos)), i);
        else
            Backend.playAlbum(i);
    }

    model: rowLimit > 0 ? tracks.slice(0, rowLimit) : tracks
    cacheBuffer: 600
    reuseItems: true

    header: Item {
        id: head
        width: root.width
        height: root.headerHeight + root.actionsHeight + 50
        readonly property bool coverReady: cover.ready

        NavArrows {
            x: 24
            y: 20
            canGoBack: root.canGoBack
            canGoForward: root.canGoForward
            onGoBack: root.goBack()
            onGoForward: root.goForward()
        }

        Item {
            id: coverBox
            x: 32
            y: root.headerHeight - 28 - height
            width: 232
            height: 232

            // Tight, so it stays inside the page's clip on the left; the
            // same shape as the cover (a circle for artists).
            RectangularShadow {
                anchors.fill: parent
                offset.y: 12
                blur: 28
                spread: -6
                radius: root.artist ? width / 2 : 12
                color: Qt.rgba(0, 0, 0, 0.5)
            }

            RoundImage {
                id: cover
                anchors.fill: parent
                visible: !root.liked && !root.genre
                radius: root.artist ? width / 2 : 12
                // Small cached cover first, the 1000 px one once it is there.
                source: root.liked ? "" : Backend.pageCover
            }

            // Liked songs: a tile in the page's colors with a heart.
            Rectangle {
                anchors.fill: parent
                visible: root.liked
                radius: 12
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.lighter(root.accent, 1.05) }
                    GradientStop { position: 1.0; color: Qt.darker(root.accent, 1.9) }
                }
                IconButton {
                    anchors.centerIn: parent
                    width: 120; height: 120
                    icon: Icons.heart
                    iconSize: 84
                    color: "white"
                    hoverColor: "white"
                    hoverBackground: "transparent"
                    hoverScale: 1
                    enabled: false
                }
            }
        }

        // Genres: a tile in the page's colors with one album tilted into
        // the corner, like the tiles on the search page.
        Rectangle {
            id: genreTile
            parent: coverBox
            anchors.fill: parent
            visible: root.genre
            readonly property color base: Theme.genreColor(root.accent, root.album?.name)
            radius: 12
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: Qt.lighter(genreTile.base, 1.15) }
                GradientStop { position: 1.0; color: Qt.darker(genreTile.base, 1.5) }
            }
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: genreMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Image {
                width: 150; height: 150
                x: parent.width - 112
                y: parent.height - 124
                rotation: 25
                source: root.genre ? Backend.pageCover : ""
                sourceSize: Qt.size(300, 300)
                asynchronous: true
                mipmap: true
                antialiasing: true
            }
        }
        Item {
            id: genreMask
            parent: coverBox
            anchors.fill: parent
            visible: false
            layer.enabled: root.genre
            Rectangle { anchors.fill: parent; radius: 12 }
        }

        Column {
            anchors.left: coverBox.right
            anchors.leftMargin: 28
            anchors.right: parent.right
            anchors.rightMargin: 32
            anchors.bottom: coverBox.bottom
            spacing: 10

            Text {
                text: root.artist ? qsTr("Artist") : root.genre ? qsTr("Genre")
                    : (root.mixed ? qsTr("Playlist") : qsTr("Album"))
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.Medium
            }
            // The title shrinks until it fits one line, down to 32 px; only
            // then it wraps. Qt's fontSizeMode kept the height of the wrapped
            // text after shrinking it to one line, which left a gap.
            Text {
                id: title
                readonly property int base: text.length > 34 ? 40 : (text.length > 18 ? 56 : 80)
                width: parent.width
                text: root.album?.name ?? ""
                // Hidden while renaming; the TextInput inside takes its place.
                color: root.renaming ? "transparent" : Theme.text
                font.family: Theme.font
                font.weight: Font.Black
                font.letterSpacing: -1.5
                font.pixelSize: Math.max(32, Math.min(base, Math.floor(base * 0.97 * width
                                                                       / Math.max(1, titleWidth.advanceWidth))))
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                elide: Text.ElideRight
                lineHeight: 0.95
                TextMetrics {
                    id: titleWidth
                    font.family: Theme.font
                    font.weight: Font.Black
                    font.letterSpacing: -1.5
                    font.pixelSize: title.base
                    text: title.text
                }
                HoverHandler {
                    enabled: root.canRename
                    cursorShape: Qt.IBeamCursor
                }
                TapHandler {
                    enabled: root.canRename && !root.renaming
                    onTapped: root.renaming = true
                }
                // Renaming: the same text, editable, in place.
                TextInput {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.renaming
                    color: Theme.text
                    selectionColor: Qt.alpha(root.accent, 0.5)
                    font: title.font
                    clip: true
                    onVisibleChanged: {
                        if (!visible)
                            return;
                        text = title.text;
                        forceActiveFocus();
                        selectAll();
                    }
                    Keys.onReturnPressed: root.commitRename(text)
                    Keys.onEnterPressed: root.commitRename(text)
                    Keys.onEscapePressed: root.renaming = false
                    onActiveFocusChanged: if (!activeFocus && root.renaming) root.commitRename(text)
                }
            }
            Row {
                spacing: 6
                topPadding: 6
                ArtistLinks {
                    visible: !root.artist && !root.genre
                    credit: root.liked ? qsTr("Your favorites")
                        : (root.album?.kind === "playlist" ? (root.album?.owner ?? "") : (root.album?.artist ?? ""))
                    // An album's artists lead to their pages.
                    linked: root.album?.kind === "album"
                    artistId: root.album?.artistId ?? ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
                Text {
                    readonly property var a: root.album
                    text: !a ? "" : root.artist ? qsTr("%n releases", "", a.releaseCount ?? 0)
                        : root.genre ? [qsTr("%n albums", "", a.albumCount ?? 0),
                                        a.songCount ? qsTr("%n songs", "", a.songCount) : ""].filter(x => x).join("  •  ")
                        : [a.year, qsTr("%n songs", "", a.tracks.length), Icons.longDuration(a.duration)]
                              .filter(x => x).map(x => "• " + x).join("  ")
                    color: Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: 15
                }
            }
        }

        // Action row.
        Row {
            x: 32
            y: root.headerHeight + (root.actionsHeight - root.playSize) / 2
            spacing: 22

            IconButton {
                width: root.playSize; height: root.playSize
                scale: root.playScale
                opacity: root.playOpacity
                icon: root.queued && Backend.playing ? Icons.pause : Icons.play
                onClicked: root.queued ? Backend.togglePause() : root.playFrom(0)
                iconSize: 26
                color: "#0b0b10"
                hoverColor: "#0b0b10"
                background: root.accent
                hoverBackground: Qt.lighter(root.accent, 1.12)
                hoverScale: 1.07
                Behavior on background { ColorAnimation { duration: Theme.slow } }
            }
            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.shuffle; iconSize: 26; width: 44; height: 44
                hoverBackground: "transparent"
                active: Backend.shuffle
                activeColor: root.accent
                showDot: true
                onClicked: Backend.toggleShuffle()
            }
            // Likes the album or artist, which adds it to the library.
            IconButton {
                readonly property bool liked: {
                    const id = root.album?.id ?? "";
                    const changes = JSON.parse(Backend.starChanges);
                    return id in changes ? changes[id] : !!root.album?.starred;
                }
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.mixed || root.artist
                icon: liked ? Icons.heart : Icons.heartOutline
                iconSize: 26; width: 44; height: 44
                color: liked ? root.accent : Theme.textDim
                hoverColor: liked ? Qt.lighter(root.accent, 1.15) : Theme.text
                hoverBackground: "transparent"
                onClicked: Backend.togglePageStar()
            }
            IconButton {
                id: moreButton
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.more
                iconSize: 26
                width: 44; height: 44
                hoverBackground: "transparent"
                onClicked: Menus.open(root.album.kind, { id: root.album.id, name: root.album.name,
                                                         artistId: root.album.artistId },
                                      moreButton, 0, moreButton.height)
            }
            // Filter the list by title, artist or album.
            IconButton {
                visible: root.sortable
                anchors.verticalCenter: parent.verticalCenter
                icon: Icons.search
                iconSize: 22
                width: 44; height: 44
                hoverBackground: "transparent"
                active: root.filterOpen || root.filter !== ""
                activeColor: root.accent
                onClicked: {
                    root.filterOpen = !root.filterOpen;
                    if (root.filterOpen)
                        Qt.callLater(() => filterInput.forceActiveFocus());
                    else
                        root.filter = "";
                }
            }
            Rectangle {
                visible: width > 1
                anchors.verticalCenter: parent.verticalCenter
                width: root.filterOpen ? 240 : 0
                height: 38
                radius: 19
                color: Qt.rgba(1, 1, 1, 0.1)
                clip: true
                Behavior on width { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }
                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    selectionColor: Qt.alpha(root.accent, 0.5)
                    font.family: Theme.font
                    font.pixelSize: 14
                    text: root.filter
                    onTextChanged: root.filter = text
                    Keys.onEscapePressed: { root.filter = ""; root.filterOpen = false; }
                }
                Text {
                    anchors.left: filterInput.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: filterInput.text === ""
                    text: qsTr("Find in this list")
                    color: Theme.textFaint
                    font.family: Theme.font
                    font.pixelSize: 14
                }
            }
        }

        // Artists: a "Popular" heading instead of column titles.
        Text {
            x: 32
            y: root.headerHeight + root.actionsHeight + 4
            visible: root.artist
            text: qsTr("Popular")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 22
            font.weight: Font.Bold
        }

        // Column titles, at the same x as the row columns (TrackRow).
        Item {
            id: columns
            visible: !root.artist
            x: 32
            y: root.headerHeight + root.actionsHeight
            width: root.width - 64
            height: 40
            readonly property bool wide: root.mixed && width > 760

            Text {
                x: 16; width: 32
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: "#"
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
            }
            SortHead {
                x: root.mixed ? 112 : 64
                label: qsTr("Title")
                key: "title"
            }
            SortHead {
                x: Math.round(columns.width * 0.42)
                visible: columns.wide
                label: qsTr("Album")
                key: "album"
            }
            SortHead {
                x: columns.width - 132 - 120
                visible: columns.wide && root.liked
                label: qsTr("Date added")
                key: "added"
            }
            Text {
                anchors.right: clockButton.left
                anchors.verticalCenter: parent.verticalCenter
                visible: root.sortKey === "duration"
                text: root.sortDesc ? "▼" : "▲"
                color: root.accent
                font.pixelSize: 10
            }
            IconButton {
                id: clockButton
                anchors.right: parent.right
                anchors.rightMargin: 28
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28
                icon: Icons.clock
                iconSize: 17
                hoverBackground: "transparent"
                enabled: root.sortable
                active: root.sortKey === "duration"
                activeColor: root.accent
                onClicked: root.cycleSort("duration")
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Qt.rgba(1, 1, 1, 0.1)
            }
        }
    }

    // ListView sets each delegate's x itself, so the row's indent lives in
    // a full-width wrapper.
    delegate: Item {
        id: slot
        required property var modelData
        required property int index
        width: root.width
        height: row.height

        TrackRow {
            id: row
            x: 32
            width: root.width - 64
            track: slot.modelData
            index: slot.index
            accent: root.accent
            wide: root.mixed
            // In your own playlist a song's menu can remove it from there.
            menuExtra: Object.assign(root.canRename ? { playlistId: root.album.id, index: slot.modelData.pos } : {},
                                     group.length > 1 ? { groupLiked: root.pickedLiked() } : {})
            selected: root.picked.includes(slot.index)
            group: selected && root.picked.length > 1 ? root.pickedIds : []
            onSelect: modifiers => root.pick(slot.index, modifiers)
            // The playing song is marked wherever it shows, like Spotify,
            // not only on the page its queue came from.
            current: slot.modelData.id === root.nowId
            playing: current && Backend.playing
            onPlay: current ? Backend.togglePause() : root.playFrom(slot.index)
        }
    }

    // Artists: the discography and the biography below the popular songs.
    footer: Column {
        width: root.width
        spacing: 0

        // "See all" under a genre's first ten songs.
        Text {
            x: 32 + 16
            topPadding: 12
            visible: root.genre && (root.album?.tracks.length ?? 0) > 10
            text: root.expanded ? qsTr("Show less") : qsTr("See all %n songs", "", root.album?.tracks.length ?? 0)
            color: seeAll.hovered ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: Font.Bold
            HoverHandler { id: seeAll; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.expanded = !root.expanded }
        }

        Cards {
            x: 32; width: root.width - 64; topPadding: 28
            title: qsTr("Albums")
            items: root.artist ? root.releaseCards(root.album?.albums)
                 : root.genre ? (root.album?.albums ?? []).slice(0, root.genreCards).map(
                       r => ({ id: r.id, name: r.name, coverId: r.coverId,
                               sub: [r.year, r.artist].filter(x => x).join(" • ") }))
                 : []
            onOpened: id => Backend.openAlbum(id)
        }
        Text {
            x: 32 + 8
            topPadding: 12
            visible: root.genre && (root.album?.albums.length ?? 0) > root.genreCards
            text: qsTr("Show more albums")
            color: moreAlbums.hovered ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: Font.Bold
            HoverHandler { id: moreAlbums; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.genreCards += 60 }
        }

        Cards {
            x: 32; width: root.width - 64; topPadding: 28
            title: qsTr("Singles and EPs")
            items: root.artist ? root.releaseCards(root.album?.singles) : []
            onOpened: id => Backend.openAlbum(id)
        }

        Column {
            visible: root.artist && !!root.album?.bio
            x: 32
            width: root.width - 64
            topPadding: 28
            spacing: 12
            Text {
                text: qsTr("About")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.Bold
            }
            Text {
                width: parent.width
                text: root.album?.bio ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 15
                lineHeight: 1.3
                wrapMode: Text.WordWrap
                maximumLineCount: 6
                elide: Text.ElideRight
            }
        }

        Item { width: 1; height: root.bottomInset + 32 }
    }

    function releaseCards(list) {
        return (list ?? []).map(r => ({ id: r.id, name: r.name, coverId: r.coverId,
                                        sub: [r.year, r.type].filter(x => x).join(" • ") }));
    }

    // A column title; in sortable lists a click sorts by it.
    component SortHead: Text {
        id: head
        property string label
        property string key
        readonly property bool on: root.sortKey === key
        anchors.verticalCenter: parent.verticalCenter
        text: label + (on ? (root.sortDesc ? "  ▼" : "  ▲") : "")
        color: on ? root.accent : (headHover.hovered && root.sortable ? Theme.text : Theme.textDim)
        font.family: Theme.font
        font.pixelSize: 14
        HoverHandler { id: headHover; enabled: root.sortable; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: root.sortable; onTapped: root.cycleSort(head.key) }
    }
}
