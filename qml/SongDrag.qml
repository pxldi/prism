pragma Singleton
import QtQuick

// A song dragged from a track row towards a playlist in the sidebar. Rows
// and the sidebar live in their own files and cannot see each other, so
// they meet here; Main draws the dragged label and delivers the drop.
QtObject {
    property bool active: false
    // { id, title, artist }
    property var song: null
    // The pointer, in window coordinates.
    property point at
    signal released

    function begin(s, source, x, y) {
        song = s;
        at = source.mapToItem(null, x, y);
        active = true;
    }
    function move(source, x, y) {
        at = source.mapToItem(null, x, y);
    }
    function end() {
        if (!active)
            return;
        released();
        active = false;
        song = null;
    }
    function cancel() {
        active = false;
        song = null;
    }
}
