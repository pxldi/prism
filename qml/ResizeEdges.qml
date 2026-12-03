import QtQuick

// Invisible grips along the edges and corners of the frameless window. They
// only hand the press to the compositor, which does the actual resize.
Item {
    id: root

    signal resize(int edges)
    readonly property int border: 6
    readonly property int corner: 16

    component Grip: MouseArea {
        property int edges
        hoverEnabled: true
        onPressed: root.resize(edges)
    }

    Grip { edges: Qt.LeftEdge; cursorShape: Qt.SizeHorCursor
        x: 0; y: root.corner; width: root.border; height: root.height - 2 * root.corner }
    Grip { edges: Qt.RightEdge; cursorShape: Qt.SizeHorCursor
        x: root.width - root.border; y: root.corner; width: root.border; height: root.height - 2 * root.corner }
    Grip { edges: Qt.TopEdge; cursorShape: Qt.SizeVerCursor
        x: root.corner; y: 0; width: root.width - 2 * root.corner; height: root.border }
    Grip { edges: Qt.BottomEdge; cursorShape: Qt.SizeVerCursor
        x: root.corner; y: root.height - root.border; width: root.width - 2 * root.corner; height: root.border }
    Grip { edges: Qt.TopEdge | Qt.LeftEdge; cursorShape: Qt.SizeFDiagCursor
        x: 0; y: 0; width: root.corner; height: root.corner }
    Grip { edges: Qt.TopEdge | Qt.RightEdge; cursorShape: Qt.SizeBDiagCursor
        x: root.width - root.corner; y: 0; width: root.corner; height: root.corner }
    Grip { edges: Qt.BottomEdge | Qt.LeftEdge; cursorShape: Qt.SizeBDiagCursor
        x: 0; y: root.height - root.corner; width: root.corner; height: root.corner }
    Grip { edges: Qt.BottomEdge | Qt.RightEdge; cursorShape: Qt.SizeFDiagCursor
        x: root.width - root.corner; y: root.height - root.corner; width: root.corner; height: root.corner }
}
