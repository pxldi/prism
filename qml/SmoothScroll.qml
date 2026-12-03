import QtQuick

// Wheel and touchpad scrolling for a Flickable, replacing its own: Flickable
// turns each wheel notch into a slow flick capped by maximumFlickVelocity.
//
// Mouse wheel: `step` px per notch, eased over a short animation that
// retargets on every notch, and faster when notches come in quick
// succession. Touchpad: the content follows the fingers directly and glides
// on briefly after they lift.
//
// The Flickable should have `interactive: false`, so it does not also
// handle the wheel.
WheelHandler {
    id: root

    required property Flickable flickable
    property real step: 150
    property real touchpadFactor: 1.3

    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    property real goal: 0
    property real lastNotch: 0
    property real boost: 1
    property real lastMove: 0
    property real velocity: 0 // px/s, for the glide after a touchpad swipe

    function clampY(y) {
        const f = flickable;
        return Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), y));
    }

    onWheel: event => {
        const f = flickable;
        const touchpad = event.device.type === PointerDevice.TouchPad;
        if (!ease.running && !glide.running)
            goal = f.contentY;

        if (touchpad) {
            ease.stop();
            glide.stop();
            const dy = (event.hasPixelDelta ? event.pixelDelta.y : event.angleDelta.y / 120 * 40) * touchpadFactor;
            const now = Date.now();
            const dt = Math.max(4, now - lastMove);
            lastMove = now;
            velocity = velocity * 0.5 + (-dy / dt * 1000) * 0.5;
            f.contentY = clampY(f.contentY - dy);
            goal = f.contentY;
            touchpadIdle.restart();
        } else {
            const now = Date.now();
            boost = now - lastNotch < 90 ? Math.min(boost * 1.3, 2.5) : 1;
            lastNotch = now;
            goal = clampY(goal - event.angleDelta.y / 120 * step * boost);
            ease.to = goal;
            ease.restart();
        }
        event.accepted = true;
    }

    // Handlers take no child objects, so the helpers hang off properties.
    readonly property NumberAnimation ease: NumberAnimation {
        target: root.flickable
        property: "contentY"
        duration: 260
        easing.type: Easing.OutCubic
    }

    // No touchpad event for a moment means the fingers lifted.
    readonly property Timer touchpadIdle: Timer {
        interval: 60
        onTriggered: {
            if (Math.abs(root.velocity) > 250) {
                root.goal = root.clampY(root.flickable.contentY + root.velocity * 0.28);
                root.glide.to = root.goal;
                root.glide.restart();
            }
            root.velocity = 0;
        }
    }
    readonly property NumberAnimation glide: NumberAnimation {
        target: root.flickable
        property: "contentY"
        duration: 750
        easing.type: Easing.OutQuart
    }
}
