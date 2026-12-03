import QtQuick
import QtQuick.Shapes

// Soft blobs in the cover's colors that drift on Lissajous paths. One phase
// drives all of them, so the loop is seamless. Each blob is a radial
// gradient, which needs no blur pass.
Item {
    id: root

    property var colors: []
    property color fallback: "#1c1e30"
    // Off while hidden or while the window is inactive: every frame also
    // redraws the glass panels.
    property bool active: true

    // A wash of the main color under the blobs, so no dark gaps open up
    // between them and they read as one gradient, not as separate spots.
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(wash.color, 0.22)
        QtObject {
            id: wash
            property color color: root.colors[0] ?? root.fallback
            Behavior on color { ColorAnimation { duration: Theme.slow * 2 } }
        }
    }

    property real phase: 0
    NumberAnimation on phase {
        from: 0
        to: Math.PI * 2
        duration: 90000
        loops: Animation.Infinite
        running: root.active
    }

    Repeater {
        // Center (fraction of the item), drift amplitude, frequency, size.
        model: [
            { cx: 0.28, cy: 0.15, ax: 0.10, ay: 0.06, fx: 1, fy: 2, p: 0.0, size: 1.00 },
            { cx: 0.80, cy: 0.20, ax: 0.08, ay: 0.08, fx: 2, fy: 1, p: 1.7, size: 0.90 },
            { cx: 0.55, cy: 0.55, ax: 0.14, ay: 0.06, fx: 1, fy: 1, p: 3.1, size: 0.95 },
            { cx: 0.10, cy: 0.75, ax: 0.06, ay: 0.10, fx: 1, fy: 2, p: 4.4, size: 0.85 },
            { cx: 0.90, cy: 0.85, ax: 0.07, ay: 0.06, fx: 2, fy: 1, p: 5.5, size: 0.85 },
        ]

        Shape {
            id: blob
            required property var modelData
            required property int index

            property color color: root.colors[index] ?? root.fallback
            Behavior on color { ColorAnimation { duration: Theme.slow * 2; easing.type: Easing.InOutQuad } }

            // Large enough that neighbors overlap well past their midpoints.
            readonly property real d: Math.max(root.width, root.height) * 1.15 * modelData.size
            width: d
            height: d
            x: root.width * (modelData.cx + modelData.ax * Math.sin(root.phase * modelData.fx + modelData.p)) - d / 2
            y: root.height * (modelData.cy + modelData.ay * Math.cos(root.phase * modelData.fy + modelData.p)) - d / 2
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: blob.d / 2; centerY: blob.d / 2; centerRadius: blob.d / 2
                    focalX: blob.d / 2; focalY: blob.d / 2
                    GradientStop { position: 0.0; color: Qt.alpha(blob.color, 0.5) }
                    GradientStop { position: 0.35; color: Qt.alpha(blob.color, 0.36) }
                    GradientStop { position: 0.7; color: Qt.alpha(blob.color, 0.12) }
                    GradientStop { position: 1.0; color: Qt.alpha(blob.color, 0.0) }
                }
                PathRectangle { width: blob.d; height: blob.d }
            }
        }
    }
}
