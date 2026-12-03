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
        sourceItem: root.backdrop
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

    // The scene under the panel is partly transparent, so the blurred copy
    // alone would let the sharp original show through. This base hides it.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.rgba(0.04, 0.04, 0.06, 0.7)
    }

    MultiEffect {
        anchors.fill: parent
        source: sample
        autoPaddingEnabled: false
        blurEnabled: true
        blur: root.blur
        blurMax: root.blurMax
        saturation: root.saturation
        brightness: root.brightness
        maskEnabled: true
        maskSource: mask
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

    Item {
        id: contentItem
        anchors.fill: parent
    }
}
