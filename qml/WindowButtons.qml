import QtQuick

// Minimize, maximize and close in a small glass capsule, replacing KWin's
// title bar buttons.
GlassPanel {
    id: root
    // Floats over the page: clicks and hover stay here.
    blocking: true

    property bool maximized: false
    signal minimize
    signal toggleMaximize
    signal close

    width: row.width + 12
    height: 40
    radius: height / 2

    // Over the now-playing screen the glass would show the page behind
    // that screen; a plain light capsule takes its place.
    property real overStage: 0
    glassOpacity: 1 - overStage
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.rgba(1, 1, 1, 0.08)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
        opacity: root.overStage
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2

        IconButton {
            width: 32; height: 32
            icon: Icons.minimize
            iconSize: 16
            onClicked: root.minimize()
        }
        IconButton {
            width: 32; height: 32
            icon: root.maximized ? Icons.restore : Icons.maximize
            iconSize: 16
            onClicked: root.toggleMaximize()
        }
        IconButton {
            width: 32; height: 32
            icon: Icons.close
            iconSize: 16
            hoverBackground: "#e5484d"
            hoverColor: "white"
            onClicked: root.close()
        }
    }
}
