pragma Singleton
import QtQuick

QtObject {
    readonly property string font: "Noto Sans"

    readonly property color text: "#f5f6fa"
    readonly property color textDim: Qt.rgba(1, 1, 1, 0.62)
    readonly property color textFaint: Qt.rgba(1, 1, 1, 0.42)

    // Glass panels: a faint white fill, a brighter rim at the top edge and a
    // darker one at the bottom, like light hitting a sheet of glass.
    readonly property color glassFill: Qt.rgba(1, 1, 1, 0.055)
    readonly property color glassRimTop: Qt.rgba(1, 1, 1, 0.22)
    readonly property color glassRimBottom: Qt.rgba(1, 1, 1, 0.05)
    // Strong enough to see at a glance, like Spotify's.
    readonly property color hover: Qt.rgba(1, 1, 1, 0.14)
    readonly property color pressed: Qt.rgba(1, 1, 1, 0.2)

    readonly property real radius: 18
    readonly property real radiusSmall: 8
    readonly property int gap: 8

    readonly property int fast: 140
    readonly property int medium: 260
    readonly property int slow: 650
}
