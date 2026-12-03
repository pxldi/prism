import QtQuick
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
        }
        IconButton {
            anchors.right: libraryHeader.right
            anchors.rightMargin: 2
            anchors.verticalCenter: libraryHeader.verticalCenter
            width: 34; height: 34
            icon: Icons.plus
            iconSize: 20
            onClicked: Backend.createPlaylist("", "", "")
        }

        // Filter chips: one kind at a time; a second click shows all again.
        Row {
            id: chips
            anchors.top: libraryHeader.bottom
            anchors.topMargin: 4
            x: 16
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
            anchors.topMargin: 10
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
                readonly property bool selected: modelData.id === root.currentId
                readonly property bool hovered: hover.hovered

                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }

                Rectangle {
                    anchors.fill: parent
                    radius: root.itemRadius
                    color: entry.selected ? Qt.alpha(root.accent, 0.16)
                         : tap.pressed ? Theme.pressed
                         : entry.hovered ? Theme.hover : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }

                Item {
                    id: thumb
                    x: 8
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
                        shown: entry.hovered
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
    }

    component NavItem: Item {
        id: navItem
        property string icon
        property string label
        property bool active: false
        signal clicked
        height: 44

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
            x: 6
            anchors.verticalCenter: parent.verticalCenter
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
            color: navItem.active || navItem.hovered ? Theme.text : Theme.textDim
            font.family: Theme.font
            font.pixelSize: 16
            font.weight: Font.Bold
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
    }
}
