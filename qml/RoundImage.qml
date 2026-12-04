import QtQuick
import QtQuick.Window

// A cover with rounded corners. The image is decoded at the size it is shown
// at on this screen, so the decoder does the downscaling with proper
// filtering instead of the GPU shrinking a much larger texture; the corners
// are cut in shaders/round.frag with an anti-aliased edge.
Item {
    id: root

    property alias source: image.source
    property real radius: 8
    // The size to decode at. An image whose size animates sets its largest
    // size here: decoding at every step reloads it and it flickers.
    property real decodeWidth: width
    property real decodeHeight: height
    readonly property bool ready: image.status === Image.Ready
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.rgba(1, 1, 1, 0.08)
        visible: !root.ready
    }

    Image {
        id: image
        anchors.fill: parent
        sourceSize: Qt.size(Math.ceil(root.decodeWidth * root.dpr), Math.ceil(root.decodeHeight * root.dpr))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
        visible: false
    }

    ShaderEffect {
        anchors.fill: parent
        visible: root.ready
        property var source: image
        property size size: Qt.size(width, height)
        property real radius: Math.min(root.radius, width / 2, height / 2)
        property real pixel: 1 / root.dpr
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/round.frag.qsb"
        opacity: root.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.medium } }
    }
}
