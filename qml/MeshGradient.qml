import QtQuick

// Soft blobs in the cover's colors that drift on Lissajous paths. One phase
// drives all of them, so the loop is seamless. The shader (shaders/mesh.frag)
// composes and dithers them in float, so the large gradients do not band.
ShaderEffect {
    id: root

    property var colors: []
    property color fallback: "#1c1e30"
    // Off while hidden or while the window is inactive: every frame also
    // redraws the glass panels.
    property bool active: true
    // Darkening towards the bottom, see shaders/mesh.frag.
    property real shade: 0
    // Rounded corners of the window, cut in the shader.
    property real cornerRadius: 0
    // 0..1, the bass on the now-playing screen: the blobs grow and glow.
    property real swell: 0

    // 20 steps a second are plenty for a 90 s loop and let the window
    // render a third as often while idle.
    property real phase: 0
    Timer {
        interval: 50
        repeat: true
        running: root.active
        onTriggered: root.phase = (root.phase + Math.PI * 2 * 50 / 90000) % (Math.PI * 2)
    }

    // Center (fraction of the item), drift amplitude, frequency, size.
    readonly property var paths: [
        { cx: 0.28, cy: 0.15, ax: 0.10, ay: 0.06, fx: 1, fy: 2, p: 0.0, size: 1.00 },
        { cx: 0.80, cy: 0.20, ax: 0.08, ay: 0.08, fx: 2, fy: 1, p: 1.7, size: 0.90 },
        { cx: 0.55, cy: 0.55, ax: 0.14, ay: 0.06, fx: 1, fy: 1, p: 3.1, size: 0.95 },
        { cx: 0.10, cy: 0.75, ax: 0.06, ay: 0.10, fx: 1, fy: 2, p: 4.4, size: 0.85 },
        { cx: 0.90, cy: 0.85, ax: 0.07, ay: 0.06, fx: 2, fy: 1, p: 5.5, size: 0.85 },
    ]
    function blob(i) {
        const b = paths[i];
        // Large enough that neighbors overlap well past their midpoints.
        const r = Math.max(width, height) * 0.58 * b.size * (1 + 0.18 * swell);
        return Qt.vector4d(width * (b.cx + b.ax * Math.sin(phase * b.fx + b.p)),
                           height * (b.cy + b.ay * Math.cos(phase * b.fy + b.p)),
                           r, 0.5 + 0.15 * swell);
    }

    // Colors animate on a change of album.
    component Tween: QtObject {
        property color value
        Behavior on value { ColorAnimation { duration: Theme.slow * 2; easing.type: Easing.InOutQuad } }
    }
    Tween { id: t0; value: root.colors[0] ?? root.fallback }
    Tween { id: t1; value: root.colors[1] ?? root.fallback }
    Tween { id: t2; value: root.colors[2] ?? root.fallback }
    Tween { id: t3; value: root.colors[3] ?? root.fallback }
    Tween { id: t4; value: root.colors[4] ?? root.fallback }

    // A wash of the main color under the blobs, so no dark gaps open up
    // between them and they read as one gradient.
    property vector4d wash: Qt.vector4d(t0.value.r, t0.value.g, t0.value.b, 0.22)
    property color color0: t0.value
    property color color1: t1.value
    property color color2: t2.value
    property color color3: t3.value
    property color color4: t4.value
    property vector4d blob0: blob(0)
    property vector4d blob1: blob(1)
    property vector4d blob2: blob(2)
    property vector4d blob3: blob(3)
    property vector4d blob4: blob(4)
    property size size: Qt.size(width, height)

    fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/mesh.frag.qsb"
}
