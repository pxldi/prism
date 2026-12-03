import QtQuick
import QtQuick.Effects

// The window background, in one of five styles:
//   mesh    near black with soft blobs in the cover's main colors that drift
//           slowly; no photo, only its colors
//   soft    the mesh at half strength on a dark base in the cover's own hue,
//           so the contrast stays lower than on black
//   panels  near black; only the glass panels carry the mesh (Main.qml)
//   full    the blurred cover fills the whole window
//   header  near black; the blurred cover glows only behind the album header
//           and scrolls away with it
//   black   near black with a faint wash of the cover's color at the top
// It stays slightly transparent so KWin's blur of the desktop shows through.
Item {
    id: root

    property string style: "header"
    // The window's corner radius; the mesh and the base cut their corners.
    property real cornerRadius: 0
    // Over KWin's blur the mesh lets some of the desktop through.
    property bool translucent: false
    property url cover
    property color tint: "#1c1e30"
    property color accent: "#788cff"
    // Page scroll offset; the header glow moves at half speed for depth.
    property real scroll: 0
    // Five colors from the cover, for "mesh".
    property var colors: []
    property bool animate: true

    readonly property bool full: style === "full"
    readonly property bool soft: style === "soft"
    readonly property real drift: -Math.min(scroll, 1200) * 0.5

    Behavior on tint { ColorAnimation { duration: Theme.slow; easing.type: Easing.InOutQuad } }
    Behavior on accent { ColorAnimation { duration: Theme.slow; easing.type: Easing.InOutQuad } }

    // The dark base. Over KWin's blur it is left out for the mesh style, or
    // the window would stay nearly opaque.
    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        visible: !(root.translucent && root.style === "mesh")
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: root.full ? Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.80)
                     : root.soft ? Qt.rgba(root.tint.r * 0.75, root.tint.g * 0.75, root.tint.b * 0.75, 0.94)
                                 : Qt.rgba(0.035, 0.035, 0.05, 0.93)
            }
            GradientStop {
                position: 0.55
                color: root.full ? Qt.rgba(root.tint.r * 0.45, root.tint.g * 0.45, root.tint.b * 0.45, 0.86)
                     : root.soft ? Qt.rgba(root.tint.r * 0.6, root.tint.g * 0.6, root.tint.b * 0.6, 0.94)
                                 : Qt.rgba(0.03, 0.03, 0.04, 0.94)
            }
            GradientStop {
                position: 1.0
                color: root.soft ? Qt.rgba(root.tint.r * 0.5, root.tint.g * 0.5, root.tint.b * 0.5, 0.95)
                                 : Qt.rgba(0.025, 0.025, 0.035, 0.95)
            }
        }
    }

    MeshGradient {
        anchors.fill: parent
        colors: root.colors
        fallback: root.tint
        opacity: (root.style === "mesh" ? 1 : (root.soft ? 0.5 : 0)) * (root.translucent ? 0.72 : 1)
        visible: opacity > 0
        active: visible && root.animate
        shade: 1
        cornerRadius: root.cornerRadius
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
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

    // Darkens towards the bottom so the track list stays readable. The mesh
    // does this itself, in its shader.
    Rectangle {
        anchors.fill: parent
        opacity: root.full ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
            GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.25) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }
}
