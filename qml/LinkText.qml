import QtQuick

// A name that leads somewhere (artist, album): underlined on hover, and a
// click emits `activated`. With `enabled: false` it is plain text.
Text {
    id: root

    signal activated

    font.underline: enabled && hover.hovered
    HoverHandler {
        id: hover
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        enabled: root.enabled
        onTapped: root.activated()
    }
}
