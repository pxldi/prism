import QtQuick
import QtQuick.Window
import dev.pxldi.prism

// One glass panel: navigation on top, a divider, then the library
// (playlists, liked albums and liked artists, newest first, filterable by
// kind). One panel instead of two keeps the column to one edge, like the
// main area.
Item {
    id: root

    required property Item backdrop
    property Item tintSource: null
    property Item blurSource: null
    property real radius: Theme.radius
    property string edge: "plain"
    property var coverColors: []
    // Concentric corners: an item inset by `inset` gets the panel's radius
    // minus the inset.
    readonly property real itemRadius: Math.max(6, radius - 8)
    property var items: []
    // "" shows everything; otherwise "playlist", "album" or "artist".
    property string filter: ""
    readonly property var shown: filter === "" ? items : items.filter(i => i.kind === filter)
    // The page on screen: "album" or "liked"; highlights the nav entry.
    property string view: "album"
    signal navigate(string target)
    property string currentId
    property color accent
    signal itemClicked(string kind, string id)
    // 0 is the full sidebar, 1 the narrow strip of icons and covers; Main.qml
    // animates it, so every part below moves with the panel's width.
    property real fold: 0
    readonly property bool folded: fold > 0.99
    // Text fades out in the first half of the fold and back in during the
    // second half of the unfold, so it never overflows the narrowing panel.
    readonly property real textOpacity: Math.max(0, 1 - fold * 2)
    signal toggleFold

    // The middle of a library row in window coordinates, scrolled into
    // view first; PRISM_TEST_DRAG aims there.
    function rowCenter(id) {
        const i = shown.findIndex(x => x.id === id);
        if (i < 0)
            return null;
        list.positionViewAtIndex(i, ListView.Contain);
        const row = list.itemAtIndex(i);
        return row ? row.mapToItem(null, row.width / 2, row.height / 2) : null;
    }

    // The item under the pointer and its name, for the tooltip beside the
    // narrow strip.
    property Item tipItem: null
    property string tipText
    function showTip(item, text, on) {
        if (on) {
            tipText = text;
            tipItem = item;
        } else if (tipItem === item) {
            tipItem = null;
        }
    }

    GlassPanel {
        backdrop: root.backdrop
        tintSource: root.tintSource
        blurSource: root.blurSource
        radius: root.radius
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        anchors.fill: parent

        Column {
            id: nav
            x: 12; y: 12
            width: parent.width - 24
            spacing: 4

            Repeater {
                model: [
                    { target: "home", icon: Icons.home, label: qsTr("Home") },
                    { target: "liked", icon: Icons.heart, label: qsTr("Liked Songs") },
                    { target: "search", icon: Icons.search, label: qsTr("Search") },
                ]
                NavItem {
                    required property var modelData
                    width: parent.width
                    icon: modelData.icon
                    label: modelData.label
                    tipped: root.folded
                    active: root.view === modelData.target
                    onClicked: root.navigate(modelData.target)
                }
            }
        }

        Rectangle {
            id: divider
            anchors.top: nav.bottom
            anchors.topMargin: 12
            x: 20
            width: parent.width - 40
            height: 1
            color: Qt.rgba(1, 1, 1, 0.1)
        }

        NavItem {
            id: libraryHeader
            anchors.top: divider.bottom
            anchors.topMargin: 10
            x: 12
            width: parent.width - 24
            icon: Icons.library
            label: qsTr("Your Library")
            iconOpacity: root.textOpacity
            onClicked: root.toggleFold()
        }
        IconButton {
            anchors.right: foldButton.left
            anchors.verticalCenter: libraryHeader.verticalCenter
            width: 34; height: 34
            icon: Icons.plus
            iconSize: 20
            opacity: root.textOpacity
            visible: opacity > 0
            onClicked: Backend.createPlaylist("", "", "")
        }
        // Folds the sidebar. It ends up centered on the strip, pointing the
        // other way.
        IconButton {
            id: foldButton
            readonly property real openX: libraryHeader.x + libraryHeader.width - width - 2
            x: openX + ((parent.width - width) / 2 - openX) * root.fold
            anchors.verticalCenter: libraryHeader.verticalCenter
            width: 34; height: 34
            icon: Icons.fold
            iconSize: 20
            rotation: 180 * root.fold
            onClicked: root.toggleFold()
            onHoveredChanged: root.showTip(foldButton, root.folded ? qsTr("Expand the library")
                                                                   : qsTr("Collapse the library"), hovered)
        }

        // Filter chips: one kind at a time; a second click shows all again.
        Row {
            id: chips
            anchors.top: libraryHeader.bottom
            anchors.topMargin: 4 * (1 - root.fold)
            x: 16
            width: parent.width - 32
            height: 30 * (1 - root.fold)
            clip: true
            opacity: root.textOpacity
            visible: opacity > 0
            spacing: 8
            Repeater {
                model: [
                    { kind: "playlist", label: qsTr("Playlists") },
                    { kind: "album", label: qsTr("Albums") },
                    { kind: "artist", label: qsTr("Artists") },
                ]
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool selected: root.filter === modelData.kind
                    width: chipText.implicitWidth + 24
                    height: 30
                    radius: 15
                    color: selected ? Qt.alpha(root.accent, 0.22)
                         : chipHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: selected ? Qt.alpha(root.accent, 0.45) : Qt.rgba(1, 1, 1, 0.08)
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                    HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.filter = chip.selected ? "" : chip.modelData.kind }
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: chip.modelData.label
                        color: chip.selected ? Theme.text : Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                    }
                }
            }
        }

        ListView {
            id: list
            anchors.top: chips.bottom
            anchors.topMargin: 10 - 4 * root.fold
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 8
            clip: true
            spacing: 2
            model: root.shown
            boundsBehavior: Flickable.StopAtBounds
            interactive: false
            reuseItems: true

            delegate: Item {
                id: entry
                required property var modelData
                width: ListView.view.width
                height: 64

                readonly property bool artist: modelData.kind === "artist"
                // Only your own playlists take songs dragged from a page.
                readonly property bool takesSongs: modelData.kind === "playlist" && modelData.by === Backend.username
                readonly property bool dropTarget: drop.containsDrag
                readonly property bool selected: modelData.id === root.currentId
                readonly property bool hovered: hover.hovered

                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                onHoveredChanged: root.showTip(entry, modelData.name, hovered && root.folded)

                // While a song is dragged, what cannot take it steps back.
                opacity: SongDrag.active && !takesSongs ? 0.35 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.fast } }

                DropArea {
                    id: drop
                    anchors.fill: parent
                    enabled: entry.takesSongs
                    keys: ["prism/song"]
                    onDropped: SongDrag.song.ids
                               ? Backend.addToPlaylist(entry.modelData.id, "songs", JSON.stringify(SongDrag.song.ids))
                               : Backend.addToPlaylist(entry.modelData.id, "song", SongDrag.song.id)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.itemRadius
                    color: entry.dropTarget ? Qt.alpha(root.accent, 0.3)
                         : entry.selected ? Qt.alpha(root.accent, 0.16)
                         : tap.pressed ? Theme.pressed
                         : entry.hovered ? Theme.hover : "transparent"
                    border.width: entry.dropTarget ? 1 : 0
                    border.color: Qt.alpha(root.accent, 0.7)
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }

                // Centered on the narrow strip once folded.
                Item {
                    id: thumb
                    x: 8 + ((parent.width - width) / 2 - 8) * root.fold
                    anchors.verticalCenter: parent.verticalCenter
                    width: 48; height: 48

                    Rectangle {
                        anchors.fill: parent
                        radius: entry.artist ? width / 2 : 6
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }
                    // Rounded on disk (covers.rs), artists as circles; fetched
                    // when the row first shows.
                    Image {
                        anchors.fill: parent
                        source: {
                            void Backend.coversVersion;
                            return Backend.coverUrl(entry.modelData.coverId ?? "", 96, entry.artist ? 48 : 12);
                        }
                        sourceSize: Qt.size(96, 96)
                        asynchronous: true
                        smooth: true
                        mipmap: true
                    }
                    PlayButton {
                        id: entryPlay
                        anchors.fill: parent
                        // Folded, a click on the cover opens it.
                        shown: entry.hovered && root.fold < 0.01
                        kind: entry.modelData.kind
                        itemId: entry.modelData.id
                        radius: entry.artist ? width / 2 : 6
                    }
                }

                Column {
                    anchors.left: thumb.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: root.textOpacity
                    visible: opacity > 0
                    spacing: 3

                    Text {
                        width: parent.width
                        text: entry.modelData.name
                        color: entry.selected ? root.accent : Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        Behavior on color { ColorAnimation { duration: Theme.medium } }
                    }
                    Text {
                        width: parent.width
                        text: entry.modelData.by ? entry.modelData.label + " • " + entry.modelData.by
                                                 : entry.modelData.label
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }

                TapHandler {
                    id: tap
                    onTapped: point => {
                        if (!entryPlay.hit(entry, point.position))
                            root.itemClicked(entry.modelData.kind, entry.modelData.id);
                    }
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: point => Menus.open(entry.modelData.kind, entry.modelData, entry,
                                                  point.position.x, point.position.y)
                }
            }
        }

        // Wheel input for the list, on its own item over it: a handler inside
        // the ListView would sit on its moving content.
        Item {
            anchors.fill: list
            SmoothScroll { flickable: list; step: 90 }
        }

        // A song dragged near the list's top or bottom edge scrolls it, so
        // every playlist can be reached.
        Timer {
            interval: 16
            repeat: true
            running: SongDrag.active
            onTriggered: {
                const p = list.mapFromItem(null, SongDrag.at.x, SongDrag.at.y);
                if (p.x < 0 || p.x > list.width || p.y < -24 || p.y > list.height + 24)
                    return;
                const edge = 48;
                const speed = p.y < edge ? -Math.min(edge, edge - p.y)
                            : p.y > list.height - edge ? Math.min(edge, p.y - (list.height - edge)) : 0;
                if (speed === 0)
                    return;
                const top = list.originY;
                const bottom = Math.max(top, list.originY + list.contentHeight - list.height);
                list.contentY = Math.max(top, Math.min(bottom, list.contentY + speed * 0.4));
            }
        }
    }

    // The tooltip sits on the window's content item, above the pages and
    // bars declared after the sidebar.
    Rectangle {
        id: tooltip
        parent: root.Window.contentItem
        z: 100
        property bool open: false
        x: root.mapToItem(parent, root.width + 10, 0).x
        width: tipLabel.implicitWidth + 20
        height: 30
        radius: 8
        color: Qt.rgba(0.11, 0.11, 0.13, 0.96)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        opacity: open ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Behavior on y {
            enabled: tooltip.open
            NumberAnimation { duration: Theme.fast; easing.type: Easing.OutCubic }
        }
        Text {
            id: tipLabel
            anchors.centerIn: parent
            text: root.tipText
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        // The position is taken when the pointer arrives: a binding to
        // mapToItem would not follow the list's scrolling anyway.
        Connections {
            target: root
            function onTipItemChanged() { tooltip.place() }
        }
        function place() {
            if (!root.tipItem) {
                openDelay.stop();
                closeDelay.restart();
                return;
            }
            y = root.tipItem.mapToItem(parent, 0, root.tipItem.height / 2).y - height / 2;
            closeDelay.stop();
            if (!open)
                openDelay.restart();
        }
        Timer { id: openDelay; interval: 400; onTriggered: tooltip.open = true }
        // Short, so moving from one row to the next keeps it open.
        Timer { id: closeDelay; interval: 120; onTriggered: tooltip.open = false }
        Connections {
            target: list
            function onContentYChanged() { root.tipItem = null }
        }
    }

    component NavItem: Item {
        id: navItem
        property string icon
        property string label
        property bool active: false
        property real iconOpacity: 1
        // Shows the label in the tooltip while hovered.
        property bool tipped: false
        signal clicked
        height: 44
        clip: true
        onHoveredChanged: root.showTip(navItem, label, hovered && tipped)

        readonly property bool hovered: navHover.hovered
        HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: navItem.clicked() }
        // Liked Songs has a menu too (play, queue).
        TapHandler {
            enabled: navItem.label === qsTr("Liked Songs")
            acceptedButtons: Qt.RightButton
            onTapped: point => Menus.open("liked", { id: "liked", name: navItem.label }, navItem,
                                          point.position.x, point.position.y)
        }

        Rectangle {
            anchors.fill: parent
            radius: root.itemRadius
            color: navItem.active ? Qt.alpha(root.accent, 0.16)
                 : navItem.hovered ? Theme.hover : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
        IconButton {
            id: navIcon
            x: 6 + ((parent.width - width) / 2 - 6) * root.fold
            anchors.verticalCenter: parent.verticalCenter
            opacity: navItem.iconOpacity
            icon: navItem.icon
            iconSize: 24
            color: navItem.active ? root.accent : (navItem.hovered ? Theme.text : Theme.textDim)
            hoverBackground: "transparent"
            enabled: false
        }
        Text {
            anchors.left: navIcon.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: navItem.label
            opacity: root.textOpacity
            color: navItem.active || navItem.hovered ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 16
            font.weight: Font.Bold
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
    }
}
