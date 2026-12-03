import QtQuick
import QtQuick.Window
import dev.pxldi.prism

// A 24x24 icon path drawn as an image. Cheaper than a Shape where an icon
// repeats in every list row: Qt decodes each path, color and size once and
// shares the texture, while each Shape triangulates its own path when the
// row is created.
Image {
    id: root

    property string path
    property color color: "white"
    property real size: 16
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1

    width: size
    height: size
    sourceSize: Qt.size(Math.ceil(size * dpr), Math.ceil(size * dpr))
    smooth: true
    source: path === "" ? "" : Icons.svgUrl(path, color)
}
