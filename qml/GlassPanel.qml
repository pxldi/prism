import QtQuick
import QtQuick.Effects

// A rounded panel that blurs whatever part of `backdrop` lies under it.
// `backdrop` must not contain the panel, or the panel would sample itself.
Item {
    id: root

    required property Item backdrop
    property real radius: Theme.radius
    property real blur: 1.0
    property int blurMax: 64
    property color fill: Theme.glassFill
    property real saturation: 0.15
    property real brightness: 0.0
    default property alias content: contentItem.data
    // Optional color layer drawn over the blurred backdrop, for the style
    // where only the panels carry the cover's colors. Same coordinates as
    // `backdrop`.
    property Item tintSource: null
    property real tintOpacity: 0.9
    // The window's shared blurred backdrop (Main.qml). When set, the panel
    // reads its patch from it instead of capturing and blurring the scene
    // on its own. Lens mode still needs its own capture.
    property Item blurSource: null
    readonly property bool shared: blurSource !== null && !lens
    // Liquid glass (shaders/liquid.frag): the scene behind bends like
    // through a thick lens instead of only blurring. Needs the window's
    // sharp scene capture beside the blurred one.
    property bool liquid: false
    property Item sharpSource: null
    // How much of the sharp scene shows in the middle, and the detail
    // strength (text) from which the glass frosts over it; 0 = never.
    property real liquidSharpness: 0.4
    property real liquidEdgeFrost: 0.22
    readonly property bool liquidOn: liquid && shared && sharpSource !== null
    // Edge treatment: "plain" (gradient hairline), "lens" (the backdrop
    // bends at the edges, shaders/lens.frag), or one of the light modes in
    // shaders/edge.frag: "grain", "prism", "aurora".
    property string edge: "plain"
    readonly property bool lens: edge === "lens"
    readonly property int edgeMode: ({ grain: 1, prism: 2, aurora: 3 })[edge] ?? 0
    // Cover colors for the edge light.
    property color accent: "#788cff"
    property var coverColors: []
    property real bezel: Math.min(22, radius + 6)
    property real refraction: 14

    // Updated by hand: a binding over mapToItem() does not track the
    // geometry it depends on and kept sampling the wrong spot.
    property rect sampleRect
    function updateSample() {
        if (!backdrop)
            return;
        const p = mapToItem(backdrop, 0, 0);
        sampleRect = Qt.rect(p.x, p.y, width, height);
    }
    function scheduleSample() { Qt.callLater(updateSample) }
    onXChanged: scheduleSample()
    onYChanged: scheduleSample()
    onWidthChanged: scheduleSample()
    onHeightChanged: scheduleSample()
    onParentChanged: scheduleSample()
    Component.onCompleted: scheduleSample()
    // Panels nested one level deep (the sidebar's) move with their parent.
    Connections {
        target: root.parent
        function onXChanged() { root.scheduleSample() }
        function onYChanged() { root.scheduleSample() }
    }

    ShaderEffectSource {
        id: sample
        sourceItem: root.shared ? null : root.backdrop
        sourceRect: root.sampleRect
        width: root.width
        height: root.height
        live: true
        hideSource: false
        visible: false
    }

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: root.radius
        visible: false
        layer.enabled: true
    }

    // Glass over other content (a popup, the queue, the window buttons):
    // clicks and hover on it must not reach what lies below. Its own
    // controls sit above this.
    property bool blocking: false
    // Fades the glass itself, not the content: for a panel that sits over
    // the now-playing screen, which is not in `backdrop`.
    property real glassOpacity: 1
    HoverHandler { enabled: root.blocking; blocking: true }
    MouseArea {
        anchors.fill: parent
        enabled: root.blocking
        acceptedButtons: Qt.AllButtons
    }

    Item {
        id: glass
        anchors.fill: parent
        opacity: root.glassOpacity
        visible: opacity > 0

    // The scene under the panel is partly transparent, so the blurred copy
    // alone would let the sharp original show through. This base hides it.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.rgba(0.04, 0.04, 0.06, root.liquidOn ? 0.2 : 0.7)
    }

    MultiEffect {
        id: blurred
        anchors.fill: parent
        source: sample
        autoPaddingEnabled: false
        blurEnabled: true
        blur: root.blur
        blurMax: root.blurMax
        saturation: root.saturation
        brightness: root.brightness
        // With the lens the shader cuts the rounded shape itself.
        maskEnabled: !root.lens
        maskSource: mask
        visible: !root.lens && !root.shared
        layer.enabled: root.lens
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.liquidOn
        property var sharp: root.sharpSource
        property var blurred: root.blurSource
        property size size: Qt.size(width, height)
        property point offset: Qt.point(root.sampleRect.x, root.sampleRect.y)
        property size sourceSize: root.blurSource ? Qt.size(root.blurSource.width, root.blurSource.height) : Qt.size(1, 1)
        property real radius: root.radius
        property real bezel: Math.min(width, height) / 2
        property real strength: 16
        property real magnify: 1.12
        property real sharpness: root.liquidSharpness
        property real highlight: 1.0
        property real edgeFrost: root.liquidEdgeFrost
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/liquid.frag.qsb"
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.shared && !root.liquidOn
        property var source: root.blurSource
        property size size: Qt.size(width, height)
        property point offset: Qt.point(root.sampleRect.x, root.sampleRect.y)
        property size sourceSize: root.blurSource ? Qt.size(root.blurSource.width, root.blurSource.height) : Qt.size(1, 1)
        property real radius: root.radius
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/glass.frag.qsb"
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.lens
        property var source: blurred
        property size size: Qt.size(width, height)
        property real radius: root.radius
        property real bezel: root.bezel
        property real strength: root.refraction
        property real highlight: 1.0
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/lens.frag.qsb"
    }

    ShaderEffectSource {
        id: tintSample
        sourceItem: root.tintSource
        sourceRect: root.sampleRect
        width: root.width
        height: root.height
        live: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: tintSample
        visible: root.tintSource !== null
        opacity: root.tintOpacity
        maskEnabled: true
        maskSource: mask
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.fill
    }

    // Rim: a 1px border filled with a gradient, bright at the top.
    Rectangle {
        id: rim
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: 1
        visible: false
        border.color: "white"
        layer.enabled: true
    }
    Rectangle {
        id: rimGradient
        anchors.fill: parent
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.glassRimTop }
            GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.08) }
            GradientStop { position: 1.0; color: Theme.glassRimBottom }
        }
    }
    MultiEffect {
        anchors.fill: parent
        visible: root.edge === "plain"
        source: rimGradient
        maskEnabled: true
        maskSource: rim
        maskThresholdMin: 0.3
        maskSpreadAtMin: 0.3
    }

    // A soft sheen across the top third.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.edgeMode > 0
        property size size: Qt.size(width, height)
        property real radius: root.radius
        property real mode: root.edgeMode
        property color accent: root.accent
        property color color0: root.coverColors[0] ?? root.accent
        property color color1: root.coverColors[1] ?? root.accent
        property color color2: root.coverColors[2] ?? root.accent
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/edge.frag.qsb"
    }

    }

    Item {
        id: contentItem
        anchors.fill: parent
    }
}
