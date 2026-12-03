import QtQuick
import QtQuick.Effects

// Navigation on top, the album library below.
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
    property var albums: []
    // The page on screen: "album" or "liked"; highlights the nav entry.
    property string view: "album"
    signal navigate(string target)
    property string currentId
    property color accent
    signal albumClicked(string id)

    GlassPanel {
        id: nav
        backdrop: root.backdrop
        tintSource: root.tintSource
        blurSource: root.blurSource
        radius: root.radius
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        width: parent.width
        height: 160

        Column {
            anchors.fill: parent
            anchors.margins: 12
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
    }

    GlassPanel {
        backdrop: root.backdrop
        tintSource: root.tintSource
        blurSource: root.blurSource
        radius: root.radius
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        anchors.top: nav.bottom
        anchors.topMargin: Theme.gap
        anchors.bottom: parent.bottom
        width: parent.width

        NavItem {
            id: libraryHeader
            x: 12; y: 10
            width: parent.width - 24
            icon: Icons.library
            label: qsTr("Your Library")
        }

        // Filter chips. Only albums exist so far; the others are placeholders
        // for the layout.
        Row {
            id: chips
            anchors.top: libraryHeader.bottom
            anchors.topMargin: 4
            x: 16
            spacing: 8
            Repeater {
                model: [qsTr("Albums"), qsTr("Playlists"), qsTr("Artists")]
                Rectangle {
                    id: chip
                    required property string modelData
                    required property int index
                    readonly property bool selected: index === 0
                    width: chipText.implicitWidth + 24
                    height: 30
                    radius: 15
                    color: selected ? Qt.alpha(root.accent, 0.22)
                         : chipHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: selected ? Qt.alpha(root.accent, 0.45) : Qt.rgba(1, 1, 1, 0.08)
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                    HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                    Text {
                        id: chipText
                        anchors.centerIn: parent
                        text: chip.modelData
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
            model: root.albums
            boundsBehavior: Flickable.StopAtBounds
            interactive: false

            SmoothScroll { flickable: list; step: 90 }

            delegate: Item {
                id: entry
                required property var modelData
                width: ListView.view.width
                height: 64

                readonly property bool selected: modelData.id === root.currentId
                readonly property bool hovered: hover.hovered

                HoverHandler { id: hover }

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
                        radius: 6
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }
                    Image {
                        id: img
                        anchors.fill: parent
                        source: entry.modelData.cover ?? ""
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: false
                    }
                    Rectangle {
                        id: thumbMask
                        anchors.fill: parent
                        radius: 6
                        visible: false
                        layer.enabled: true
                    }
                    MultiEffect {
                        anchors.fill: parent
                        source: img
                        maskEnabled: true
                        maskSource: thumbMask
                        opacity: img.status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.medium } }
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
                        text: qsTr("Album") + " • " + entry.modelData.artist
                        color: Theme.textDim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }

                TapHandler {
                    id: tap
                    onTapped: root.albumClicked(entry.modelData.id)
                }
            }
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
