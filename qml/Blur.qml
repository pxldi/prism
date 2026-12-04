import QtQuick

// One direction of a Gaussian blur (shaders/blur.frag), for the glow of the
// NCS orb and of Galaxy. Two of them, across and down, make a full blur.
ShaderEffect {
    required property var source
    // The blur's sigma in px of this item, and its direction.
    required property real px
    property bool down: false
    // 25 taps cover three sigma either way; wider blurs space them out.
    readonly property real spacing: Math.max(1, px / 4)
    property vector2d delta: down ? Qt.vector2d(0, spacing / height) : Qt.vector2d(spacing / width, 0)
    property real sigma: px / spacing
    fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/blur.frag.qsb"
}
