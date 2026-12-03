import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// The window background, in one of four styles:
//   mesh    near black with soft blobs in the cover's main colors that drift
//           slowly; no photo, only its colors
//   full    the blurred cover fills the whole window
//   header  near black; the blurred cover glows only behind the album header
//           and scrolls away with it
//   black   near black with a faint wash of the cover's color at the top
// It stays slightly transparent so KWin's blur of the desktop shows through.
Item {
    id: root

    property string style: "header"
    property url cover
    property color tint: "#1c1e30"
    property color accent: "#788cff"
    // Page scroll offset; the header glow moves at half speed for depth.
    property real scroll: 0
    // Five colors from the cover, for "mesh".
    property var colors: []
    // Drift the mesh blobs. Off while the window is inactive, since every
    // frame also redraws the glass panels.
    property bool animate: true

    readonly property bool full: style === "full"
    readonly property real drift: -Math.min(scroll, 1200) * 0.5

    Behavior on tint { ColorAnimation { duration: Theme.slow; easing.type: Easing.InOutQuad } }
    Behavior on accent { ColorAnimation { duration: Theme.slow; easing.type: Easing.InOutQuad } }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: root.full ? Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.80)
                                 : Qt.rgba(0.035, 0.035, 0.05, 0.93)
            }
            GradientStop {
                position: 0.55
                color: root.full ? Qt.rgba(root.tint.r * 0.45, root.tint.g * 0.45, root.tint.b * 0.45, 0.86)
                                 : Qt.rgba(0.03, 0.03, 0.04, 0.94)
            }
            GradientStop { position: 1.0; color: Qt.rgba(0.025, 0.025, 0.035, 0.95) }
        }
    }

    // "mesh": blobs move on Lissajous paths driven by one phase, so the loop
    // is seamless. Each blob is a radial gradient, which needs no blur pass.
    Item {
        id: mesh
        anchors.fill: parent
        opacity: root.style === "mesh" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }

        property real phase: 0
        NumberAnimation on phase {
            from: 0
            to: Math.PI * 2
            duration: 90000
            loops: Animation.Infinite
            running: mesh.visible && root.animate
        }

        Repeater {
            // Center (fraction of the window), drift amplitude, frequency, size.
            model: [
                { cx: 0.30, cy: 0.18, ax: 0.10, ay: 0.06, fx: 1, fy: 2, p: 0.0, size: 1.00 },
                { cx: 0.78, cy: 0.22, ax: 0.08, ay: 0.08, fx: 2, fy: 1, p: 1.7, size: 0.85 },
                { cx: 0.55, cy: 0.55, ax: 0.14, ay: 0.06, fx: 1, fy: 1, p: 3.1, size: 0.90 },
                { cx: 0.12, cy: 0.70, ax: 0.06, ay: 0.10, fx: 1, fy: 2, p: 4.4, size: 0.75 },
                { cx: 0.90, cy: 0.80, ax: 0.07, ay: 0.06, fx: 2, fy: 1, p: 5.5, size: 0.80 },
            ]

            Shape {
                id: blob
                required property var modelData
                required property int index

                property color color: root.colors[index] ?? root.tint
                Behavior on color { ColorAnimation { duration: Theme.slow * 2; easing.type: Easing.InOutQuad } }

                readonly property real d: Math.max(root.width, root.height) * 0.75 * modelData.size
                width: d
                height: d
                x: root.width * (modelData.cx + modelData.ax * Math.sin(mesh.phase * modelData.fx + modelData.p)) - d / 2
                y: root.height * (modelData.cy + modelData.ay * Math.cos(mesh.phase * modelData.fy + modelData.p)) - d / 2
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeWidth: -1
                    fillGradient: RadialGradient {
                        centerX: blob.d / 2; centerY: blob.d / 2; centerRadius: blob.d / 2
                        focalX: blob.d / 2; focalY: blob.d / 2
                        GradientStop { position: 0.0; color: Qt.alpha(blob.color, 0.75) }
                        GradientStop { position: 0.4; color: Qt.alpha(blob.color, 0.42) }
                        GradientStop { position: 0.75; color: Qt.alpha(blob.color, 0.08) }
                        GradientStop { position: 1.0; color: Qt.alpha(blob.color, 0.0) }
                    }
                    PathRectangle { width: blob.d; height: blob.d }
                }
            }
        }
    }

    // Two layers so a new cover fades in over the old one.
    Item {
        id: covers
        anchors.fill: parent
        visible: false
        layer.enabled: true

        property int front: 0

        Repeater {
            id: layers
            model: 2
            Image {
                required property int index
                anchors.centerIn: parent
                // Oversized, so the blur never shows the image edges.
                width: Math.max(parent.width, parent.height) * 1.3
                height: width
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                sourceSize: Qt.size(256, 256)
                opacity: covers.front === index && status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.slow * 1.4; easing.type: Easing.InOutQuad } }
            }
        }
    }

    onCoverChanged: {
        const next = 1 - covers.front;
        layers.itemAt(next).source = cover;
        covers.front = next;
    }

    MultiEffect {
        width: parent.width
        height: parent.height
        y: root.full ? 0 : root.drift
        source: covers
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        autoPaddingEnabled: false
        saturation: root.full ? 0.5 : 0.2
        brightness: -0.1
        opacity: root.full ? 0.55 : (root.style === "header" ? 0.6 : 0)
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
    }

    // "header": the base color fades in over the glow below the album header.
    // A gradient on top fades smoothly; MultiEffect's mask only cuts hard.
    Rectangle {
        id: glowFade
        readonly property real reach: 640
        width: parent.width
        height: parent.height + 1200
        y: root.drift
        opacity: root.style === "header" || root.style === "black" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.03, 0.03, 0.04, 0.0) }
            GradientStop { position: 200 / glowFade.height; color: Qt.rgba(0.03, 0.03, 0.04, 0.25) }
            GradientStop { position: glowFade.reach / glowFade.height; color: Qt.rgba(0.03, 0.03, 0.04, 0.94) }
            GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.03, 0.04, 0.94) }
        }
    }

    // "black": only a wash of the cover color at the top.
    Rectangle {
        width: parent.width
        height: 420
        y: root.drift
        opacity: root.style === "black" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.75) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    // Darkens towards the bottom so the track list stays readable.
    Rectangle {
        anchors.fill: parent
        opacity: root.full || root.style === "mesh" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.25) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }
}
