import QtQuick

// Wheel and touchpad scrolling for a Flickable, replacing its own: Flickable
// turns each wheel notch into a slow flick capped by maximumFlickVelocity.
//
// Mouse wheel: scrolls the way Chromium does, which is what Spotify's app
// is built on (measured from a screen recording of Spotify: about 120 px per
// notch, done in about 200 ms, no tail). Each notch moves the target; the
// content then follows a cubic curve from its current position and speed to
// the target, so a notch mid-movement changes the course without a jump in
// speed, and the movement ends exactly when the curve does. Chromium's rule
// for the duration: 200 ms for a 120 px step, falling to 100 ms at 480 px.
//
// Touchpad: the content follows the fingers through a stiff critically
// damped spring and glides on briefly after they lift.
//
// The Flickable should have `interactive: false`, so it does not also
// handle the wheel.
WheelHandler {
    id: root

    required property Flickable flickable
    // px per wheel notch
    property real step: 120
    property real touchpadFactor: 1.3
    property real touchpadRate: 45

    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad

    property bool tracking: false
    property bool spring: false

    // Wheel curve: from (curveFrom, curveSpeed) to goal over curveTime s.
    property real goal: 0
    property real curveFrom: 0
    property real curveSpeed: 0
    property real curveTime: 0.2
    property real curveElapsed: 0

    // Touchpad spring.
    property real speed: 0
    property real lastMove: 0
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

    // Cubic Hermite curve from (curveFrom, curveSpeed) to (goal, 0).
    function curveAt(u) {
        const u2 = u * u, u3 = u2 * u;
        const T = curveTime;
        return {
            y: (2 * u3 - 3 * u2 + 1) * curveFrom + (u3 - 2 * u2 + u) * T * curveSpeed + (-2 * u3 + 3 * u2) * goal,
            v: ((6 * u2 - 6 * u) * curveFrom + (3 * u2 - 4 * u + 1) * T * curveSpeed + (-6 * u2 + 6 * u) * goal) / T
        };
    }

    // Chromium's "inverse delta" duration: 12 frames at 60 Hz for 120 px or
    // less, down to 6 frames at 480 px or more.
    function durationFor(distance) {
        const frames = Math.max(6, Math.min(12, 14 - Math.abs(distance) / 60));
        return frames / 60;
    }

    onWheel: event => {
        if (event.device.type === PointerDevice.TouchPad) {
            const f = flickable;
            if (!tracking || !spring) {
                goal = f.contentY;
                speed = tracking ? curveAt(Math.min(1, curveElapsed / curveTime)).v : 0;
            }
            const dy = (event.hasPixelDelta ? event.pixelDelta.y : event.angleDelta.y / 120 * 40) * touchpadFactor;
            const now = Date.now();
            const dt = Math.max(4, now - lastMove);
            lastMove = now;
            velocity = velocity * 0.6 + (-dy / dt * 1000) * 0.4;
            gliding = false;
            spring = true;
            goal = clampY(goal - dy);
            tracking = true;
            touchpadIdle.restart();
        } else {
            notch(event.angleDelta.y);
        }
        event.accepted = true;
    }

    // One mouse wheel notch (angleDelta 120 = one notch up). Also used by
    // the scroll test in Main.qml.
    function notch(angleDelta) {
        let y = flickable.contentY;
        let v = 0;
        if (tracking && !spring) {
            const c = curveAt(Math.min(1, curveElapsed / curveTime));
            y = c.y;
            v = c.v;
        } else if (tracking && spring) {
            v = speed;
        } else {
            // Someone else moved the content (scrollbar, new page): start
            // from where it is.
            goal = y;
        }
        spring = false;
        gliding = false;
        goal = clampY(goal - angleDelta / 120 * step);
        curveFrom = y;
        curveSpeed = v;
        curveTime = durationFor(goal - y);
        curveElapsed = 0;
        tracking = true;
    }

    // Handlers take no child objects, so the helpers hang off properties.
    readonly property FrameAnimation frames: FrameAnimation {
        running: root.tracking
        onTriggered: {
            const f = root.flickable;
            const dt = Math.min(frameTime, 0.05);
            if (!root.spring) {
                root.curveElapsed += dt;
                const u = Math.min(1, root.curveElapsed / root.curveTime);
                f.contentY = root.clampY(root.curveAt(u).y);
                if (u >= 1)
                    root.tracking = false;
                return;
            }
            if (root.gliding) {
                root.goal = root.clampY(root.goal + root.velocity * dt);
                root.velocity *= Math.exp(-dt * 5);
                if (Math.abs(root.velocity) < 20)
                    root.gliding = false;
            }
            // Semi-implicit Euler on x'' = k^2 (goal - x) - 2k x', with the
            // step capped so the stiff spring stays stable after a long frame.
            const h = Math.min(dt, 0.025);
            const k = root.touchpadRate;
            root.speed += (k * k * (root.goal - f.contentY) - 2 * k * root.speed) * h;
            const y = root.clampY(f.contentY + root.speed * h);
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
                root.tracking = true;
            }
        }
    }
}
