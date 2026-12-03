import QtQuick
import dev.pxldi.prism

// Three level bars for what is playing: they move while music plays and
// settle into a still pose while it is paused. Each bar has its own pace,
// so they do not move in step.
Row {
    id: root

    property bool playing: false
    property color color: Theme.text
    property real size: 14

    spacing: 2
    height: size

    Repeater {
        // Low and high heights as parts of the size, the paused height, and
        // the time for one fall.
        model: [
            { low: 0.3, high: 1.0, rest: 0.55, ms: 380 },
            { low: 0.45, high: 0.85, rest: 1.0, ms: 300 },
            { low: 0.25, high: 0.95, rest: 0.75, ms: 460 },
        ]
        Rectangle {
            id: bar
            required property var modelData

            // The animation moves `level`; `play` fades between the moving
            // level and the still pose, so pausing never jumps.
            property real level: modelData.high
            property real play: root.playing ? 1 : 0
            Behavior on play { NumberAnimation { duration: Theme.fast } }

            anchors.bottom: parent.bottom
            width: 3
            radius: 1.5
            color: root.color
            height: root.size * (modelData.rest + (level - modelData.rest) * play)

            SequentialAnimation on level {
                running: root.playing && root.visible
                loops: Animation.Infinite
                NumberAnimation {
                    to: bar.modelData.low
                    duration: bar.modelData.ms
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    to: bar.modelData.high
                    duration: bar.modelData.ms * 0.8
                    easing.type: Easing.InOutSine
                }
            }
        }
    }
}
