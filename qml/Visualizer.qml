import QtQuick
import dev.pxldi.prism

// The now-playing visualizer, in one of three styles (Backend.visualizer).
// Rust sends a frame about every 11 ms, already smoothed; this item shows
// the newest one as it is, so nothing lags the music, and lets the values
// fall to rest while paused, when PipeWire may stop sending buffers.
Item {
    id: root

    property string style: "galaxy"
    // The stage is open and on screen.
    property bool live: false
    property point center
    property real coverSize: 300
    // Where the side panel starts: Galaxy's dots dim under it.
    property real fadeX: width
    property var colors: []
    property color accent: "#888"

    readonly property bool capturing: live && style !== "off"
    onCapturingChanged: {
        if (Backend.vizTrace)
            console.log("viz: capturing", capturing);
        Backend.setVisualizerActive(capturing);
        if (!capturing) {
            bands = [0, 0, 0, 0, 0, 0];
            fine = zeros();
            low = zeros();
            slow = zeros();
            kickAmps = [0, 0, 0, 0];
            brightness = level = kick = shakeX = shakeY = amplitude = 0;
        }
    }
    Component.onDestruction: if (capturing) Backend.setVisualizerActive(false)

    // Eased values.
    property var bands: [0, 0, 0, 0, 0, 0]
    property real brightness: 0
    property real level: 0
    property var fine: zeros()
    // The bass alone, 30 to 160 Hz.
    property var low: zeros()
    // `low` with a slower release: Trap Nation's colors trail it.
    property var slow: zeros()
    readonly property real lowPeak: Math.max(...low)
    readonly property real bass: Math.max(bands[0], bands[1])

    property real flight: 0
    // Galaxy's clocks: it turns faster while the music is loud and jolts
    // forward on each kick, and its stars fly out with a burst then.
    property real flow: 0
    property real travel: 0
    // The NCS orb: loudness from 0 to about 1, the clock its noise flows
    // by, and a seed per song.
    property real amplitude: 0
    property real noiseOffset: 0
    readonly property real seed: {
        const id = JSON.parse(Backend.nowJson || "null")?.id ?? "";
        let h = 0;
        for (let i = 0; i < id.length; i++)
            h = (h * 31 + id.charCodeAt(i)) % 997;
        return h;
    }
    // The last four kicks, newest first: seconds since each, and how hard.
    property var kickAges: [10, 10, 10, 10]
    property var kickAmps: [0, 0, 0, 0]
    // Trails the bass's loudest point, to see it jump.
    property real lastOnset: 0
    // Trap Nation shakes the cover and the shape on a hit.
    property real kick: 0
    property real shakeX: 0
    property real shakeY: 0

    function zeros() { return new Array(32).fill(0); }

    readonly property var target: {
        const v = Backend.vizFrame.split(",").map(Number);
        return v.length === 74 ? v : null;
    }

    FrameAnimation {
        running: root.capturing
        onTriggered: root.step(Math.min(frameTime, 0.1))
    }

    // PRISM_VIZ_TRACE: how old the frames are when they are drawn.
    property var ages: []
    function trace() {
        if (!target)
            return;
        ages.push(Date.now() - target[73]);
        if (ages.length >= 120) {
            ages.sort((a, b) => a - b);
            console.log("viz age ms: min", ages[0].toFixed(1), "median", ages[60].toFixed(1), "max", ages[119].toFixed(1));
            ages = [];
        }
    }

    function step(dt) {
        if (Backend.vizTrace)
            trace();
        const t = Backend.playing ? target : null;
        const k = t ? 1 : 1 - Math.exp(-dt / 0.15);
        const to = i => t ? t[i] : 0;

        bands = bands.map((v, i) => v + (to(i) - v) * k);
        brightness += (to(7) - brightness) * k;
        level += (to(8) - level) * k;
        fine = fine.map((v, i) => v + (to(9 + i) - v) * k);
        const l = low.map((v, i) => v + (to(41 + i) - v) * k);
        low = l;
        slow = slow.map((v, i) => l[i] > v ? l[i] : v + (l[i] - v) * (1 - Math.exp(-dt / 0.25)));

        // A kick is the bass jumping up: the onset detector looks at the
        // whole spectrum through a slower window and fires 20 ms later.
        // It rises over a few display frames, so it is measured against a
        // value that trails it by about 80 ms.
        const onset = Math.max(...l);
        if (onset > lastOnset + 0.3) {
            kick = Math.min(1, 0.3 + onset);
            kickAges = [0].concat(kickAges.slice(0, 3));
            kickAmps = [kick].concat(kickAmps.slice(0, 3));
            lastOnset = onset;
        } else {
            lastOnset += (onset - lastOnset) * (1 - Math.exp(-dt / 0.08));
        }
        kickAges = kickAges.map(a => a + dt);

        flight += dt * (0.5 + 5 * lowPeak);
        if (t) {
            flow += dt * (0.3 + 0.9 * level + 3 * kick);
            travel += dt * (0.01 + 0.05 * level + 0.6 * kick);
        }
        // The orb's size: the overall loudness (the song's loudest at 0.75)
        // keeps it around 0.4 to 0.7, as the original's average does, so the
        // globe inside the ring stays. The bass's loudest point, which reacts
        // within about 16 ms, adds the beat. It rises at once and falls over
        // 150 ms. Its noise flows faster while the music is loud.
        const loud = t ? 0.75 * Math.pow(10, (t[8] - 1) * 1.5) : 0;
        const size = 0.6 * loud + 0.35 * Math.pow(Math.max(...l), 3);
        amplitude = size > amplitude ? size : amplitude + (size - amplitude) * (1 - Math.exp(-dt / 0.15));
        if (t)
            noiseOffset += dt * (0.5 + amplitude) * 0.75;
        kick *= Math.exp(-dt / 0.12);
        const angle = Math.random() * Math.PI * 2;
        shakeX = Math.cos(angle) * kick * 6;
        shakeY = Math.sin(angle) * kick * 6;
    }

    // Neighbouring bands averaged, so the Trap Nation outline swells in
    // broad lobes as it does on the channel.
    function soften(a, times) {
        let v = a;
        for (let n = 0; n < times; n++)
            v = v.map((x, i) => (v[Math.max(0, i - 1)] + 2 * x + v[Math.min(31, i + 1)]) / 4);
        return v;
    }
    function v4(a, i) { return Qt.vector4d(a[i * 4], a[i * 4 + 1], a[i * 4 + 2], a[i * 4 + 3]); }

    // Galaxy's back half; Main draws the front half over the cover.
    Galaxy {
        anchors.fill: parent
        visible: root.style === "galaxy"
        viz: root
    }

    ShaderEffect {
        id: trap
        anchors.fill: parent
        visible: root.style === "trapnation"
        readonly property var f: visible ? root.soften(root.low, 1) : root.zeros()
        readonly property var s: visible ? root.soften(root.slow, 1) : root.zeros()
        property size size: Qt.size(width, height)
        property point center: Qt.point(root.center.x + root.shakeX, root.center.y + root.shakeY)
        property real radius: root.coverSize * 0.37 * (1 + 0.06 * root.lowPeak)
        // Measured on the channel: held bass notes draw thin wings out to
        // almost twice the logo's radius.
        property real len: radius * 0.6
        property real flight: root.flight
        property real bass: root.lowPeak
        property vector4d fine0: root.v4(f, 0)
        property vector4d fine1: root.v4(f, 1)
        property vector4d fine2: root.v4(f, 2)
        property vector4d fine3: root.v4(f, 3)
        property vector4d fine4: root.v4(f, 4)
        property vector4d fine5: root.v4(f, 5)
        property vector4d fine6: root.v4(f, 6)
        property vector4d fine7: root.v4(f, 7)
        property vector4d slow0: root.v4(s, 0)
        property vector4d slow1: root.v4(s, 1)
        property vector4d slow2: root.v4(s, 2)
        property vector4d slow3: root.v4(s, 3)
        property vector4d slow4: root.v4(s, 4)
        property vector4d slow5: root.v4(s, 5)
        property vector4d slow6: root.v4(s, 6)
        property vector4d slow7: root.v4(s, 7)
        fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/trapnation.frag.qsb"
    }

    // The NCS orb: seven meshes of dots (see ncs.vert), then a tight and a
    // wide Gaussian blur of them (shaders/blur.frag), at half and a quarter
    // of the resolution, which shaders/ncsglow.frag adds back as light. The
    // tight one is the original's, 1 % of the orb's box.
    Item {
        id: ncs
        anchors.fill: parent
        visible: root.style === "ncs"
        readonly property real extent: root.coverSize * 0.65
        // Loudness plus a punch on each kick, as in the orb's "aurora" motion.
        readonly property real amplitude: Math.min(1, root.amplitude + 0.15 * root.kick)
        // The song's color, light so the globe's lines read on the dark
        // stage; ncs.frag whitens the ring. The glow is a little deeper.
        readonly property real hue: Math.max(0, root.accent.hslHue)
        readonly property color color: Qt.hsla(hue, 0.9, 0.8, 1)
        readonly property color glow: Qt.hsla(hue, 0.8, 0.66, 1)

        Item {
            id: orb
            anchors.fill: parent
            Repeater {
                model: ncs.visible ? 7 : 0
                ShaderEffect {
                    required property int index
                    anchors.fill: parent
                    // 322 dots across and 46 down, two vertices each way.
                    mesh: GridMesh { resolution: Qt.size(643, 91) }
                    property point center: root.center
                    property real extent: ncs.extent
                    property real firstRow: index * 46
                    property real noiseOffset: root.noiseOffset
                    property real amplitude: ncs.amplitude
                    property real seed: root.seed
                    property real sphereRadius: 0.675 + 0.225 * Math.min(1, ncs.amplitude)
                    property real feather: Math.pow(ncs.amplitude + 3, 2) * 45 / 1568
                    property color color: ncs.color
                    vertexShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/ncs.vert.qsb"
                    fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/ncs.frag.qsb"
                }
            }
        }
        // Each pass is drawn only into a texture: a ShaderEffectSource of no
        // size hides its item and shows nothing itself.
        ShaderEffectSource { id: dotsTex; sourceItem: orb; hideSource: true }
        Blur { id: tightX; width: ncs.width / 2; height: ncs.height / 2; source: dotsTex; px: ncs.extent * 0.02 / 2 }
        ShaderEffectSource { id: tightXTex; sourceItem: tightX; hideSource: true }
        Blur { id: tightY; width: tightX.width; height: tightX.height; source: tightXTex; px: tightX.px; down: true }
        ShaderEffectSource { id: tightTex; sourceItem: tightY; hideSource: true }
        Blur { id: wideX; width: ncs.width / 4; height: ncs.height / 4; source: dotsTex; px: ncs.extent * 0.07 / 4 }
        ShaderEffectSource { id: wideXTex; sourceItem: wideX; hideSource: true }
        Blur { id: wideY; width: wideX.width; height: wideX.height; source: wideXTex; px: wideX.px; down: true }
        ShaderEffectSource { id: wideTex; sourceItem: wideY; hideSource: true }
        ShaderEffect {
            anchors.fill: parent
            property var dots: dotsTex
            property var tight: tightTex
            property var wide: wideTex
            property color color: ncs.glow
            fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/ncsglow.frag.qsb"
        }
    }
}
