import QtQuick

// Wheel and touchpad scrolling for a Flickable, replacing its own: Flickable
// turns each wheel notch into a slow flick capped by maximumFlickVelocity.
//
// Input only moves a goal. Once per rendered frame a critically damped
// spring pulls the content towards it: a new notch changes the pull, never
// the speed itself, so the speed stays continuous and nothing overshoots.
// Restarting an eased animation per notch, and plain exponential smoothing
// after it, both made the speed jump at every notch.
//
// The Flickable should have `interactive: false`, so it does not also
// handle the wheel.
WheelHandler {
    id: root

    required property Flickable flickable
    // px per wheel notch
    property real step: 100
    property real touchpadFactor: 1.3
    // Spring stiffness, 1/s. A critically damped spring settles in about
    // 5 / rate seconds: 22 gives about 230 ms for a notch.
    property real wheelRate: 22
    property real touchpadRate: 45

    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    property real goal: 0
    // The goal eased in over ~30 ms, which is what the spring follows: a
    // notch then ramps the spring's pull up instead of yanking it.
    property real chase: 0
    property real speed: 0 // px/s of the content
    property bool tracking: false
    property real rate: wheelRate
    property real lastNotch: 0
    property real boost: 1
    property real lastMove: 0
    // px/s, for the glide after a touchpad swipe
    property real velocity: 0
    property bool gliding: false

    // Positions are contentY values; a ListView with a header starts at
    // originY, not 0.
    function minY() {
        return flickable.originY;
    }
    function maxY() {
        return flickable.originY + Math.max(0, flickable.contentHeight - flickable.height);
    }
    function clampY(y) {
        return Math.max(minY(), Math.min(maxY(), y));
    }

    onWheel: event => {
        const f = flickable;
        // Someone else moved the content (scrollbar, new album): start
        // from where it is.
        if (!tracking) {
            goal = f.contentY;
            chase = goal;
            speed = 0;
        }

        if (event.device.type === PointerDevice.TouchPad) {
            const dy = (event.hasPixelDelta ? event.pixelDelta.y : event.angleDelta.y / 120 * 40) * touchpadFactor;
            const now = Date.now();
            const dt = Math.max(4, now - lastMove);
            lastMove = now;
            velocity = velocity * 0.6 + (-dy / dt * 1000) * 0.4;
            gliding = false;
            rate = touchpadRate;
            goal = clampY(goal - dy);
            touchpadIdle.restart();
        } else {
            notch(event.angleDelta.y);
        }
        tracking = true;
        event.accepted = true;
    }

    // One mouse wheel notch (angleDelta 120 = one notch up). Also used by
    // the scroll test in Main.qml.
    function notch(angleDelta) {
        if (!tracking) {
            goal = flickable.contentY;
            chase = goal;
            speed = 0;
        }
        const now = Date.now();
        boost = now - lastNotch < 90 ? Math.min(boost * 1.15, 1.6) : 1;
        lastNotch = now;
        gliding = false;
        rate = wheelRate;
        goal = clampY(goal - angleDelta / 120 * step * boost);
        tracking = true;
    }

    // Handlers take no child objects, so the helpers hang off properties.
    readonly property FrameAnimation frames: FrameAnimation {
        running: root.tracking
        onTriggered: {
            const f = root.flickable;
            // Capped so the stiff touchpad spring stays stable after a long frame.
            const dt = Math.min(frameTime, 0.025);
            if (root.gliding) {
                root.goal = root.clampY(root.goal + root.velocity * dt);
                root.velocity *= Math.exp(-dt * 5);
                if (Math.abs(root.velocity) < 20)
                    root.gliding = false;
            }
            root.chase += (root.goal - root.chase) * (1 - Math.exp(-dt * 35));
            // Semi-implicit Euler on x'' = k^2 (chase - x) - 2k x'.
            const k = root.rate;
            const accel = k * k * (root.chase - f.contentY) - 2 * k * root.speed;
            root.speed += accel * dt;
            const y = root.clampY(f.contentY + root.speed * dt);
            if (y === root.minY() || y === root.maxY())
                root.speed = 0;
            if (Math.abs(root.goal - y) < 0.5 && Math.abs(root.speed) < 8 && !root.gliding) {
                f.contentY = root.goal;
                root.speed = 0;
                root.tracking = false;
            } else {
                f.contentY = y;
            }
        }
    }

    // No touchpad event for a moment means the fingers lifted.
    readonly property Timer touchpadIdle: Timer {
        interval: 60
        onTriggered: {
            if (Math.abs(root.velocity) > 250) {
                root.gliding = true;
                root.rate = root.touchpadRate;
                root.tracking = true;
            }
        }
    }
}
