pragma Singleton
import QtQuick
import dev.pxldi.prism

// The sleep timer: pauses after some minutes or at the end of the song.
// The player fades out first, over 12 seconds or the song's last 3.
Item {
    id: root

    // "off", "minutes" or "song".
    property string mode: "off"
    // Minutes mode: when it runs out, in ms since the epoch.
    property real until: 0
    // Seconds until the music stops, for the menu.
    property real remaining: 0
    property bool fading: false
    readonly property bool running: mode !== "off"

    function start(minutes) {
        Backend.cancelSleep();
        fading = false;
        until = Date.now() + minutes * 60000;
        mode = "minutes";
        tick();
    }
    function atSongEnd() {
        Backend.cancelSleep();
        fading = false;
        mode = "song";
        tick();
    }
    function stop() {
        Backend.cancelSleep();
        fading = false;
        mode = "off";
        finish.stop();
    }

    function tick() {
        if (mode === "minutes") {
            remaining = (until - Date.now()) / 1000;
        } else if (mode === "song") {
            // With crossfade the next song starts blending in before the
            // end, so the fade has to be done by then.
            remaining = Math.max(0, Backend.duration - Backend.position - Backend.crossfade);
        } else {
            return;
        }
        const fade = mode === "song" ? 3 : 12;
        if (!fading && remaining <= fade && (mode === "minutes" || Backend.playing)) {
            fading = true;
            Backend.fadeToSleep(Math.max(0.3, remaining));
            finish.interval = Math.max(0.3, remaining) * 1000 + 500;
            finish.restart();
        }
    }

    Timer {
        interval: 250
        repeat: true
        running: root.running && !root.fading
        onTriggered: root.tick()
    }
    Timer {
        id: finish
        onTriggered: {
            root.mode = "off";
            root.fading = false;
        }
    }
}
