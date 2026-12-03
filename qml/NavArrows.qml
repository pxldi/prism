import QtQuick
import dev.pxldi.prism

// Back and forward through the pages, at the top left of every page.
// Main keeps the history; an arrow with nowhere to go is dimmed.
Row {
    id: root

    property bool canGoBack: false
    property bool canGoForward: false
    signal goBack
    signal goForward

    spacing: 8

    IconButton {
        icon: Icons.back
        iconSize: 22
        enabled: root.canGoBack
        color: enabled ? Theme.text : Theme.textFaint
        background: Qt.rgba(0, 0, 0, 0.28)
        hoverBackground: Qt.rgba(0, 0, 0, 0.45)
        onClicked: root.goBack()
    }
    IconButton {
        icon: Icons.forward
        iconSize: 22
        enabled: root.canGoForward
        color: enabled ? Theme.text : Theme.textFaint
        background: Qt.rgba(0, 0, 0, 0.28)
        hoverBackground: Qt.rgba(0, 0, 0, 0.45)
        onClicked: root.goForward()
    }
}
