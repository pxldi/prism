import QtQuick
import dev.pxldi.prism

// Heart for a song: filled in the accent color when liked. Likes made in
// this session (Backend.starChanges) win over the song's saved state.
IconButton {
    id: root

    property var track: null
    property color accent

    readonly property bool liked: {
        const id = track?.id;
        if (!id)
            return false;
        const changes = JSON.parse(Backend.starChanges);
        return id in changes ? changes[id] : !!track.starred;
    }
    width: 32
    height: 32
    visible: track !== null
    icon: liked ? Icons.heart : Icons.heartOutline
    iconSize: 18
    color: liked ? accent : Theme.textDim
    hoverColor: liked ? Qt.lighter(accent, 1.15) : Theme.text
    onClicked: Backend.toggleStar(track.id)
}
