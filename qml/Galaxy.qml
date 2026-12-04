import QtQuick
import dev.pxldi.prism

// The "Galaxy" visualizer (shaders/galaxy.vert): a spiral disc of dots and a
// ring around the cover. It is drawn in two passes, the back half under the
// cover by Visualizer and the front half over it by Main, so the disc and
// the ring pass behind the cover at the top and in front of it at the
// bottom.
Item {
    id: root

    // The Visualizer whose music this shows, in this item's coordinates.
    required property Item viz
    property bool front: false

    readonly property var f: visible ? viz.soften(viz.fine, 1) : viz.zeros()
    // The top third of the spectrum, for the stars.
    readonly property real treble: Math.min(1, 1.4 * f.slice(21).reduce((a, b) => a + b, 0) / 11)
    // NowPlayingStage draws the cover at half its size. The ring reaches a
    // little past the cover's usual box, as far as the left column allows.
    readonly property real side: viz.coverSize / 4
    readonly property real ringRadius: Math.min(viz.coverSize * 0.6, viz.center.x - 30, viz.fadeX - viz.center.x - 30)
    // The cover's colors, vivid and lifted so they glow on the dark stage; a cover
    // with fewer colors repeats them.
    readonly property var tones: {
        const src = viz.colors.length > 0 ? viz.colors : [viz.accent];
        return [0, 1, 2, 3, 4].map(i => {
            const c = Qt.color(src[i % src.length]);
            return Qt.hsla(Math.max(0, c.hslHue), Math.max(0.75, c.hslSaturation), 0.62, 1);
        });
    }

    // The core's glow, behind everything; only the back pass draws it.
    ShaderEffect {
        anchors.fill: parent
        visible: !root.front
        property size size: Qt.size(width, height)
        property point center: root.viz.center
        // The disc's tilt and roll, as in galaxy.vert.
        property size radii: Qt.size(root.side * 2.6, root.side * 2.6 * Math.cos(1.02))
        property real roll: -0.2
        property real strength: 0.15 + 0.75 * root.viz.lowPeak
        property color color: root.tones[0]
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/core.frag.qsb"
    }
    Item {
        id: dots
        anchors.fill: parent

        Repeater {
            // The stars around (behind everything, so only in the back
            // pass), the disc's 14400 dots and the ring's 420 × 12.
            model: !root.visible ? [] : (root.front ? [] : [{ kind: 2, cols: 40, rows: 30 }])
                .concat([{ kind: 0, cols: 120, rows: 120 }, { kind: 1, cols: 420, rows: 12 }])
            ShaderEffect {
                required property var modelData
                anchors.fill: parent
                mesh: GridMesh { resolution: Qt.size(2 * modelData.cols - 1, 2 * modelData.rows - 1) }
                property point center: root.viz.center
                property real side: root.side
                property real ringRadius: root.ringRadius
                property real kind: modelData.kind
                property real cols: modelData.cols
                property real rows: modelData.rows
                property real front: root.front ? 1 : 0
                property real spin: root.viz.flow * 0.35
                property real flow: root.viz.flow
                property real travel: root.viz.travel
                property real age: root.viz.kickAges[0]
                property real hit: root.viz.kickAmps[0]
                property real bass: root.viz.lowPeak
                property real kick: root.viz.kick
                property real treble: root.treble
                property real fadeX: root.viz.fadeX
                property color color0: root.tones[0]
                property color color1: root.tones[1]
                property color color2: root.tones[2]
                property color color3: root.tones[3]
                property color color4: root.tones[4]
                property vector4d fine0: root.viz.v4(root.f, 0)
                property vector4d fine1: root.viz.v4(root.f, 1)
                property vector4d fine2: root.viz.v4(root.f, 2)
                property vector4d fine3: root.viz.v4(root.f, 3)
                property vector4d fine4: root.viz.v4(root.f, 4)
                property vector4d fine5: root.viz.v4(root.f, 5)
                property vector4d fine6: root.viz.v4(root.f, 6)
                property vector4d fine7: root.viz.v4(root.f, 7)
                vertexShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/galaxy.vert.qsb"
                fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/galaxy.frag.qsb"
            }
        }
    }

    // A bloom: the dots blurred at half resolution and added back as light.
    // Each pass is drawn only into a texture: a ShaderEffectSource of no
    // size hides its item and shows nothing itself.
    ShaderEffectSource { id: dotsTex; sourceItem: dots; hideSource: true }
    Blur { id: glowX; width: root.width / 2; height: root.height / 2; source: dotsTex; px: root.ringRadius * 0.02 }
    ShaderEffectSource { id: glowXTex; sourceItem: glowX; hideSource: true }
    Blur { id: glowY; width: glowX.width; height: glowX.height; source: glowXTex; px: glowX.px; down: true }
    ShaderEffectSource { id: glowTex; sourceItem: glowY; hideSource: true }
    ShaderEffect {
        anchors.fill: parent
        property var dots: dotsTex
        property var glow: glowTex
        property real gain: 0.45 + 0.7 * root.viz.lowPeak
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/bloom.frag.qsb"
    }
}
