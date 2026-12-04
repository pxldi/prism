//! Taps prism's own playback in PipeWire for the visualizer. The capture
//! stream links to mpv's output stream only, never to a sink's monitor, so
//! other applications' sound never reaches the visualizer. It runs only
//! while the visualizer is on screen.
//!
//! Analysis and drawing take about 35 ms that no window can save: telling
//! 30 Hz from 60 Hz takes a few of their cycles. So while a visualizer
//! style is on, mpv plays into a PipeWire loopback ("prism.sync") that
//! holds the sound back on its way to the speakers, and the capture reads
//! mpv's stream before the delay. The picture lands a little before the
//! beat, as on the channels' videos: a late picture is noticed at about
//! 45 ms, an early one only at about 125 ms.

use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use pipewire as pw;
use pw::spa;
use pw::spa::param::format::{MediaSubtype, MediaType};
use pw::spa::param::format_utils;
use pw::spa::pod::Pod;
use pw::types::ObjectType;

use crate::spectrum::{Analyzer, Frame};

/// How often frames go to the UI at most.
const FRAME_GAP: Duration = Duration::from_millis(4);

/// The loopback's sink, as mpv's audio-device names it.
pub const SYNC_DEVICE: &str = "pipewire/prism.sync";
const SYNC_SINK: &str = "prism.sync";
const SYNC_OUT: &str = "prism.sync.out";
/// What the loopback adds on top of the one quantum it costs anyway: the
/// sound then reaches the speakers about 60 ms after the capture sees it,
/// some 25 ms after the picture.
const SYNC_DELAY_S: f32 = 0.05;

enum Cmd {
    Active(bool),
    /// Route through the loopback to this target ("" for the default
    /// output), or stop routing; the sender learns when mpv can use it.
    Route(Option<String>, std::sync::mpsc::Sender<bool>),
}

pub struct Capture {
    switch: Box<dyn Fn(bool)>,
    route: Box<dyn Fn(Option<String>) -> bool>,
}

impl Capture {
    /// Starts the PipeWire thread; it captures nothing until switched on.
    /// `emit` gets every new frame, and a still frame when capture stops.
    pub fn spawn(emit: impl Fn(Frame) + Send + 'static) -> Self {
        if std::env::var_os("PRISM_FAKE_VIZ").is_some() {
            return Self::fake(emit);
        }
        let (tx, rx) = pw::channel::channel::<Cmd>();
        std::thread::spawn(move || {
            if let Err(e) = run(rx, emit) {
                eprintln!("prism: visualizer: {e}");
            }
        });
        let route_tx = tx.clone();
        Self {
            switch: Box::new(move |active| {
                let _ = tx.send(Cmd::Active(active));
            }),
            route: Box::new(move |target| {
                let (done, ready) = std::sync::mpsc::channel();
                if route_tx.send(Cmd::Route(target, done)).is_err() {
                    return false;
                }
                ready.recv_timeout(Duration::from_secs(2)).unwrap_or(false)
            }),
        }
    }

    pub fn set_active(&self, active: bool) {
        (self.switch)(active);
    }

    /// Puts the delay loopback in front of `target` (a PipeWire node name,
    /// "" for the default output), or removes it with `None`. Returns
    /// whether mpv can now play to SYNC_DEVICE.
    pub fn route(&self, target: Option<String>) -> bool {
        (self.route)(target)
    }

    /// Analyzes a made-up song instead of the playback (PRISM_FAKE_VIZ), so
    /// screenshots taken without audio output still show the visualizer.
    /// PRISM_FAKE_VIZ may name a raw mono f32 48 kHz file to loop instead.
    fn fake(emit: impl Fn(Frame) + Send + 'static) -> Self {
        let file: Option<Vec<f32>> = std::env::var("PRISM_FAKE_VIZ")
            .ok()
            .and_then(|p| std::fs::read(p).ok())
            .map(|b| b.as_chunks::<4>().0.iter().map(|s| f32::from_le_bytes(*s)).collect())
            .filter(|v: &Vec<f32>| !v.is_empty());
        let active = Arc::new(AtomicBool::new(false));
        let flag = active.clone();
        std::thread::spawn(move || {
            let rate = 48000.0;
            let mut analyzer = Analyzer::new(rate);
            let mut n = 0u64;
            let mut last = Instant::now();
            loop {
                std::thread::sleep(Duration::from_millis(10));
                if !flag.load(Ordering::Relaxed) {
                    continue;
                }
                let chunk: Vec<f32> = (0..480)
                    .map(|_| {
                        n += 1;
                        match &file {
                            Some(f) => f[n as usize % f.len()],
                            None => fake_song(n as f32 / rate),
                        }
                    })
                    .collect();
                if let Some(frame) = analyzer.push(&chunk)
                    && last.elapsed() >= FRAME_GAP
                {
                    last = Instant::now();
                    emit(frame);
                }
            }
        });
        Self {
            switch: Box::new(move |on| active.store(on, Ordering::Relaxed)),
            route: Box::new(|_| false),
        }
    }
}

/// A kick on every beat at 124 bpm, a bass line, a chord and hi-hats.
fn fake_song(t: f32) -> f32 {
    use std::f32::consts::TAU;
    let beat = 60.0 / 124.0;
    let in_beat = t % beat;
    let kick = (TAU * (50.0 + 90.0 * (-in_beat * 30.0).exp()) * in_beat).sin() * (-in_beat * 9.0).exp();
    let bar = (t / (beat * 4.0)) as usize % 4;
    let root = [55.0, 43.65, 49.0, 41.2][bar];
    let bass = (TAU * root * t).sin() * 0.35;
    let chord: f32 = [2.0, 2.52, 3.0, 4.0]
        .iter()
        .map(|m| (TAU * root * 4.0 * m * t).sin())
        .sum::<f32>()
        * 0.05;
    let off = (t + beat / 2.0) % beat;
    let noise = ((t * 12345.678).sin() * 43758.547).fract() * 2.0 - 1.0;
    let hat = noise * (-off * 60.0).exp() * 0.25;
    kick * 0.9 + bass + chord + hat
}

struct Data {
    analyzer: Analyzer,
    channels: usize,
    last: Instant,
    trace: bool,
    called: Instant,
}

#[derive(Default)]
struct State {
    active: bool,
    /// PipeWire clients that belong to this process: mpv's among them.
    own_clients: HashSet<u32>,
    /// Output streams: node id to (client id, object serial).
    outputs: HashMap<u32, (u32, String)>,
    target: Option<String>,
    stream: Option<(pw::stream::StreamRc, pw::stream::StreamListener<Data>)>,
    /// The delay loopback, while routing.
    module: Option<std::ptr::NonNull<pw::sys::pw_impl_module>>,
    /// Told once the loopback's sink shows up.
    sync_ready: Option<std::sync::mpsc::Sender<bool>>,
}

impl Drop for State {
    fn drop(&mut self) {
        if let Some(module) = self.module.take() {
            // SAFETY: the module came from pw_context_load_module on this
            // thread's context, which outlives the state.
            unsafe { pw::sys::pw_impl_module_destroy(module.as_ptr()) };
        }
    }
}

fn run(rx: pw::channel::Receiver<Cmd>, emit: impl Fn(Frame) + Send + 'static) -> Result<(), pw::Error> {
    pw::init();
    let mainloop = pw::main_loop::MainLoopRc::new(None)?;
    let context = pw::context::ContextRc::new(&mainloop, None)?;
    let core = context.connect_rc(None)?;
    let registry = core.get_registry_rc()?;
    let state = Rc::new(RefCell::new(State::default()));
    let emit: Rc<dyn Fn(Frame)> = Rc::new(emit);
    let pid = std::process::id().to_string();

    let update = {
        let state = state.clone();
        let core = core.clone();
        let emit = emit.clone();
        Rc::new(move || reconnect(&state, &core, &emit))
    };

    let _registry_listener = registry
        .add_listener_local()
        .global({
            let state = state.clone();
            let update = update.clone();
            move |obj| {
                let Some(props) = obj.props else { return };
                match obj.type_ {
                    ObjectType::Client => {
                        let ours = props
                            .get("pipewire.sec.pid")
                            .or_else(|| props.get("application.process.id"))
                            == Some(pid.as_str());
                        if ours {
                            state.borrow_mut().own_clients.insert(obj.id);
                            update();
                        }
                    }
                    ObjectType::Node if props.get("node.name") == Some(SYNC_SINK) => {
                        if let Some(ready) = state.borrow_mut().sync_ready.take() {
                            let _ = ready.send(true);
                        }
                    }
                    // The loopback's own output is prism's too, but it
                    // carries the delayed sound.
                    ObjectType::Node
                        if props.get("media.class") == Some("Stream/Output/Audio")
                            && props.get("node.name") != Some(SYNC_OUT) =>
                    {
                        let client = props.get("client.id").and_then(|c| c.parse().ok());
                        let serial = props.get("object.serial").map(str::to_string);
                        if let (Some(client), Some(serial)) = (client, serial) {
                            state.borrow_mut().outputs.insert(obj.id, (client, serial));
                            update();
                        }
                    }
                    _ => {}
                }
            }
        })
        .global_remove({
            let state = state.clone();
            let update = update.clone();
            move |id| {
                let removed = {
                    let mut s = state.borrow_mut();
                    s.own_clients.remove(&id) | s.outputs.remove(&id).is_some()
                };
                if removed {
                    update();
                }
            }
        })
        .register();

    let _receiver = rx.attach(mainloop.loop_(), {
        let state = state.clone();
        let update = update.clone();
        let context = context.clone();
        move |cmd| match cmd {
            Cmd::Active(active) => {
                state.borrow_mut().active = active;
                update();
            }
            Cmd::Route(target, ready) => {
                let mut s = state.borrow_mut();
                if let Some(module) = s.module.take() {
                    // SAFETY: loaded below on this context, destroyed once.
                    unsafe { pw::sys::pw_impl_module_destroy(module.as_ptr()) };
                }
                let Some(target) = target else {
                    let _ = ready.send(false);
                    return;
                };
                match load_loopback(&context, &target) {
                    Some(module) => {
                        s.module = Some(module);
                        s.sync_ready = Some(ready);
                    }
                    None => {
                        eprintln!("prism: visualizer: could not load the delay loopback");
                        let _ = ready.send(false);
                    }
                }
            }
        }
    });

    mainloop.run();
    Ok(())
}

fn load_loopback(context: &pw::context::ContextRc, target: &str) -> Option<std::ptr::NonNull<pw::sys::pw_impl_module>> {
    let target = if target.is_empty() {
        String::new()
    } else {
        // Never the default output instead: a test's silent sink must not
        // turn into the speakers.
        format!(
            "target.object = \"{}\" node.dont-fallback = true",
            target.replace('"', "")
        )
    };
    // A virtual sink with no priority, so it never becomes the default
    // output for other applications.
    let args = format!(
        "{{ node.description = \"prism\" target.delay.sec = {SYNC_DELAY_S} \
         capture.props = {{ node.name = \"{SYNC_SINK}\" media.class = \"Audio/Sink\" \
           audio.position = [ FL FR ] node.virtual = true priority.session = 0 priority.driver = 0 }} \
         playback.props = {{ node.name = \"{SYNC_OUT}\" node.description = \"prism\" \
           audio.position = [ FL FR ] stream.dont-remix = true {target} }} }}"
    );
    let name = std::ffi::CString::new("libpipewire-module-loopback").ok()?;
    let args = std::ffi::CString::new(args).ok()?;
    // SAFETY: the context pointer is live for this call; PipeWire copies
    // both strings.
    let module = unsafe {
        pw::sys::pw_context_load_module(context.as_raw_ptr(), name.as_ptr(), args.as_ptr(), std::ptr::null_mut())
    };
    std::ptr::NonNull::new(module)
}

/// Links the capture to prism's newest output stream while active, and
/// drops it otherwise.
fn reconnect(state: &Rc<RefCell<State>>, core: &pw::core::CoreRc, emit: &Rc<dyn Fn(Frame)>) {
    let want = {
        let s = state.borrow();
        if s.active {
            s.outputs
                .iter()
                .filter(|(_, (client, _))| s.own_clients.contains(client))
                .max_by_key(|(id, _)| **id)
                .map(|(_, (_, serial))| serial.clone())
        } else {
            None
        }
    };
    if want == state.borrow().target {
        return;
    }
    if std::env::var_os("PRISM_VIZ_TRACE").is_some() {
        let s = state.borrow();
        eprintln!(
            "viz: target {:?} -> {want:?}; active {}, own clients {:?}, outputs {:?}",
            s.target, s.active, s.own_clients, s.outputs
        );
    }
    let old = {
        let mut s = state.borrow_mut();
        s.target = want.clone();
        s.stream.take()
    };
    if let Some((stream, listener)) = old {
        let _ = stream.disconnect();
        drop(listener);
        emit(Frame::default());
    }
    if let Some(serial) = want {
        match open(core, &serial, emit.clone()) {
            Ok(pair) => state.borrow_mut().stream = Some(pair),
            Err(e) => eprintln!("prism: visualizer: {e}"),
        }
    }
}

fn open(
    core: &pw::core::CoreRc,
    serial: &str,
    emit: Rc<dyn Fn(Frame)>,
) -> Result<(pw::stream::StreamRc, pw::stream::StreamListener<Data>), pw::Error> {
    let props = pw::properties::properties! {
        *pw::keys::MEDIA_TYPE => "Audio",
        *pw::keys::MEDIA_CATEGORY => "Capture",
        *pw::keys::MEDIA_ROLE => "Music",
        *pw::keys::TARGET_OBJECT => serial,
        // The capture follows this one stream; when mpv replaces it, prism
        // links a new capture itself.
        *pw::keys::NODE_DONT_RECONNECT => "true",
        *pw::keys::NODE_PASSIVE => "true",
        *pw::keys::APP_NAME => "prism visualizer",
    };
    let stream = pw::stream::StreamRc::new(core.clone(), "prism-visualizer", props)?;
    let data = Data {
        analyzer: Analyzer::new(48000.0),
        channels: 2,
        last: Instant::now(),
        trace: std::env::var_os("PRISM_VIZ_TRACE").is_some(),
        called: Instant::now(),
    };
    let listener = stream
        .add_local_listener_with_user_data(data)
        .state_changed(|_, _, old, new| {
            if std::env::var_os("PRISM_VIZ_TRACE").is_some() {
                eprintln!("viz: stream {old:?} -> {new:?}");
            }
        })
        .param_changed(|_, data, id, param| {
            let Some(param) = param else { return };
            if id != spa::param::ParamType::Format.as_raw() {
                return;
            }
            let Ok((MediaType::Audio, MediaSubtype::Raw)) = format_utils::parse_format(param) else {
                return;
            };
            let mut info = spa::param::audio::AudioInfoRaw::new();
            if info.parse(param).is_ok() {
                data.channels = (info.channels() as usize).max(1);
                data.analyzer.set_rate(info.rate() as f32);
            }
        })
        .process(move |stream, data| {
            let Some(mut buffer) = stream.dequeue_buffer() else {
                return;
            };
            if data.trace {
                let gap = data.called.elapsed();
                data.called = Instant::now();
                eprintln!(
                    "viz: {} bytes, {:.1} ms since the last buffer",
                    buffer.datas_mut()[0].chunk().size(),
                    gap.as_secs_f64() * 1000.0
                );
            }
            let datas = buffer.datas_mut();
            let Some(first) = datas.first_mut() else { return };
            let size = first.chunk().size() as usize;
            let offset = first.chunk().offset() as usize;
            let Some(bytes) = first.data() else { return };
            let bytes = &bytes[offset.min(bytes.len())..(offset + size).min(bytes.len())];
            let channels = data.channels;
            let mono: Vec<f32> = bytes
                .chunks_exact(4 * channels)
                .map(|frame| {
                    frame
                        .as_chunks::<4>()
                        .0
                        .iter()
                        .map(|s| f32::from_le_bytes(*s))
                        .sum::<f32>()
                        / channels as f32
                })
                .collect();
            if let Some(frame) = data.analyzer.push(&mono)
                && data.last.elapsed() >= FRAME_GAP
            {
                data.last = Instant::now();
                emit(frame);
            }
        })
        .register()?;

    // F32 at the graph's own rate and channel count.
    let mut info = spa::param::audio::AudioInfoRaw::new();
    info.set_format(spa::param::audio::AudioFormat::F32LE);
    let object = spa::pod::Object {
        type_: spa::utils::SpaTypes::ObjectParamFormat.as_raw(),
        id: spa::param::ParamType::EnumFormat.as_raw(),
        properties: info.into(),
    };
    let bytes: Vec<u8> = spa::pod::serialize::PodSerializer::serialize(
        std::io::Cursor::new(Vec::new()),
        &spa::pod::Value::Object(object),
    )
    .map_err(|_| pw::Error::CreationFailed)?
    .0
    .into_inner();
    let mut params = [Pod::from_bytes(&bytes).ok_or(pw::Error::CreationFailed)?];
    stream.connect(
        spa::utils::Direction::Input,
        None,
        pw::stream::StreamFlags::AUTOCONNECT | pw::stream::StreamFlags::MAP_BUFFERS,
        &mut params,
    )?;
    Ok((stream, listener))
}
