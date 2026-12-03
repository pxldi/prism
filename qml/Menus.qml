pragma Singleton
import QtQuick

// The way any item asks for the right-click menu. Rows, cards and the
// sidebar live in their own files and cannot reach the window's menu, so
// they call open() and Main shows the menu where the click was.
QtObject {
    // kind: "song", "album", "playlist", "artist" or "liked".
    // item: { id, name, artistId?, albumId?, starred? }; at: window coordinates.
    signal requested(string kind, var item, point at)

    function open(kind, item, source, x, y) {
        requested(kind, item, source.mapToItem(null, x, y));
    }
}
