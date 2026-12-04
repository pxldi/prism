//! Playback through libmpv. mpv holds the whole queue as its playlist, so it
//! can play gaplessly and prefetch the next track itself.
//!
//! Two mpv players ("decks") take turns, so one song can fade out while the
//! next fades in. The active deck holds the queue, and only its events reach
//! the app. A crossfade loads the queue into the other deck at the next
//! song, makes that deck the active one, and ramps the two volumes; the old
//! deck stops when its song has faded out. Skips use a short crossfade, and
//! pause and play ramp the volume.

use std::f64::consts::FRAC_PI_2;
use std::sync::atomic::{AtomicBool, AtomicI64, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use libmpv2::events::{Event, PropertyData};
use libmpv2::{Format, Mpv, mpv_end_file_reason};

#[derive(Debug, Clone)]
pub enum PlayerEvent {
    /// Seconds into the current track.
    Position(f64),
    Duration(f64),
    Paused(bool),
    /// Index in the queue; -1 when nothing is loaded.
    Index(i64),
    /// mpv has nothing left to play.
    Idle(bool),
    /// The user or the player jumped inside the track.
    Seeked,
    Error(String),
}

/// How long pause and play take to fade, and a skip to blend.
const PAUSE_FADE: f64 = 0.25;
const PLAY_FADE: f64 = 0.35;
const SKIP_FADE: f64 = 0.8;
/// A deck that has not started its song after this long gives up its
/// crossfade, and the other deck plays on.
const START_TIMEOUT: Duration = Duration::from_secs(4);

/// The equalizer's bands, in Hz, an octave apart.
pub const EQ_BANDS: [f64; 10] = [31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0];

pub struct Player {
    inner: Arc<Inner>,
}

type Emit = Box<dyn Fn(PlayerEvent) + Send>;

struct Inner {
    decks: [Arc<Mpv>; 2],
    active: AtomicUsize,
    /// A deck loading a queue for a crossfade holds back its events until it
    /// reports this index; -1 when it waits for nothing.
    expect: [AtomicI64; 2],
    /// The user's volume, 0..1, and each deck's fade, 0..1.
    mix: Mutex<([f64; 2], f64)>,
    /// Every action bumps it; a ramp started before stops.
    generation: AtomicU64,
    /// Seconds two songs overlap; 0 is off.
    crossfade: Mutex<f64>,
    /// Short fades on pause, play and skip.
    fades: AtomicBool,
    /// Whether the next song may blend into this one. Not within an album
    /// that plays gaplessly.
    blend_next: AtomicBool,
    /// A crossfade is running: the deck that is not active is fading out.
    fading: AtomicBool,
    /// The sleep timer's fade, 0..1, on top of both decks. Its own ramp,
    /// so a pause, play or skip during it does not stop the timer.
    sleep: Mutex<f64>,
    /// Bumped to stop a running sleep fade.
    sleep_run: AtomicU64,
    emit: Mutex<Option<Emit>>,
}

impl Player {
    /// `paused` starts mpv paused, so its first pause report already says
    /// so; a restored queue must never look like it started playing.
    pub fn new(paused: bool, replaygain: &str, audio_device: &str) -> Result<Self, String> {
        // Qt sets the process locale from the environment; mpv refuses to
        // start unless numbers are formatted the C way.
        // SAFETY: called on the GUI thread before mpv or any other thread
        // that reads the locale exists.
        unsafe { libc::setlocale(libc::LC_NUMERIC, c"C".as_ptr()) };
        let deck = || -> Result<Arc<Mpv>, String> {
            let mpv = Mpv::with_initializer(|init| {
                for (key, value) in [
                    ("vid", "no"),
                    ("audio-display", "no"),
                    ("terminal", "no"),
                    ("input-default-bindings", "no"),
                    ("ytdl", "no"),
                    ("idle", "yes"),
                    ("gapless-audio", "yes"),
                    ("prefetch-playlist", "yes"),
                    ("replaygain", replaygain),
                    ("audio-device", audio_device),
                    ("replaygain-clip", "no"),
                    ("audio-client-name", "prism"),
                    ("cache", "yes"),
                    ("pause", if paused { "yes" } else { "no" }),
                ] {
                    init.set_option(key, value)?;
                }
                // Tests run with PRISM_AO=null so nothing reaches the speakers.
                if let Ok(ao) = std::env::var("PRISM_AO") {
                    init.set_option("ao", ao.as_str())?;
                }
                Ok(())
            })
            .map_err(|e| format!("mpv: {e}"))?;
            Ok(Arc::new(mpv))
        };
        Ok(Self {
            inner: Arc::new(Inner {
                decks: [deck()?, deck()?],
                active: AtomicUsize::new(0),
                expect: [AtomicI64::new(-1), AtomicI64::new(-1)],
                mix: Mutex::new(([1.0, 1.0], 1.0)),
                generation: AtomicU64::new(0),
                crossfade: Mutex::new(0.0),
                fades: AtomicBool::new(false),
                blend_next: AtomicBool::new(true),
                fading: AtomicBool::new(false),
                sleep: Mutex::new(1.0),
                sleep_run: AtomicU64::new(0),
                emit: Mutex::new(None),
            }),
        })
    }

    /// Starts the threads that turn mpv events into `PlayerEvent`s.
    pub fn spawn_events(&self, emit: impl Fn(PlayerEvent) + Send + 'static) {
        *self.inner.emit.lock().unwrap() = Some(Box::new(emit));
        for k in 0..2 {
            let inner = self.inner.clone();
            std::thread::spawn(move || inner.events(k));
        }
    }

    /// Replaces the queue and starts playing at `start`, or stays paused
    /// there. The playlist is built completely before playback starts, so
    /// mpv's index never points at a track it is not playing.
    pub fn load(&self, urls: &[String], start: usize, paused: bool) -> Result<(), String> {
        if start >= urls.len() {
            return Err("empty queue".into());
        }
        let inner = &self.inner;
        // A new queue over a playing one blends in like a skip.
        if !paused && inner.fades.load(Ordering::Relaxed) && inner.playing() {
            inner.blend_into(urls, start as i64, SKIP_FADE);
            return Ok(());
        }
        inner.interrupt();
        inner.set_gain(inner.active(), 1.0);
        let deck = inner.deck();
        cmd(deck, "stop", &[])?;
        for url in urls {
            cmd(deck, "loadfile", &[url, "append"])?;
        }
        deck.set_property("playlist-pos", start as i64)
            .map_err(|e| e.to_string())?;
        deck.set_property("pause", paused).map_err(|e| e.to_string())
    }

    /// Puts new tracks around the one playing, which keeps playing: `before`
    /// goes in front of it, `after` behind it. Its index ends up at
    /// `before.len()`.
    pub fn rebuild_around_current(&self, before: &[String], after: &[String]) -> Result<(), String> {
        let deck = self.inner.deck();
        // Clears everything except the file playing.
        cmd(deck, "playlist-clear", &[])?;
        for url in after {
            cmd(deck, "loadfile", &[url, "append"])?;
        }
        for (i, url) in before.iter().enumerate() {
            cmd(deck, "loadfile", &[url, "insert-at", &i.to_string()])?;
        }
        Ok(())
    }

    /// Puts tracks into the playlist starting at `at`, in order; the track
    /// playing keeps playing.
    pub fn insert_at(&self, urls: &[String], at: usize) -> Result<(), String> {
        let deck = self.inner.deck();
        for (i, url) in urls.iter().enumerate() {
            cmd(deck, "loadfile", &[url, "insert-at", &(at + i).to_string()])?;
        }
        Ok(())
    }

    /// "off", "all" (the queue) or "one" (the current track).
    pub fn set_repeat(&self, mode: &str) {
        for deck in &self.inner.decks {
            let _ = deck.set_property("loop-file", if mode == "one" { "inf" } else { "no" });
            let _ = deck.set_property("loop-playlist", if mode == "all" { "inf" } else { "no" });
        }
    }

    pub fn stop(&self) {
        self.inner.interrupt();
        for deck in &self.inner.decks {
            let _ = cmd(deck, "stop", &[]);
        }
    }

    /// One gain in dB per band of `EQ_BANDS`. All zero takes the filter out
    /// of the chain. Both decks get it, so a crossfade sounds the same.
    pub fn set_equalizer(&self, gains: &[f64]) {
        let af = equalizer_filter(gains);
        for deck in &self.inner.decks {
            let _ = deck.set_property("af", af.as_str());
        }
    }

    pub fn set_replaygain(&self, mode: &str) {
        for deck in &self.inner.decks {
            let _ = deck.set_property("replaygain", mode);
        }
    }

    pub fn set_audio_device(&self, name: &str) {
        for deck in &self.inner.decks {
            let _ = deck.set_property("audio-device", name);
            // The same name may stand for a new node: the visualizer's
            // loopback is rebuilt for a new output, and mpv would stay on
            // the old one.
            let _ = deck.command("ao-reload", &[]);
        }
    }

    /// The outputs mpv can play to, as (name, description); "auto" first.
    pub fn audio_devices(&self) -> Vec<(String, String)> {
        let json: String = self.inner.deck().get_property("audio-device-list").unwrap_or_default();
        let all = serde_json::from_str::<Vec<serde_json::Value>>(&json)
            .unwrap_or_default()
            .into_iter()
            .filter_map(|d| {
                Some((
                    d["name"].as_str()?.to_string(),
                    d["description"].as_str().unwrap_or_default().to_string(),
                ))
            })
            .collect();
        tidy_devices(all)
    }

    pub fn remove(&self, index: usize) -> Result<(), String> {
        cmd(self.inner.deck(), "playlist-remove", &[&index.to_string()])
    }

    /// Moves the entry at `from` so it ends up at index `to`. mpv's own
    /// target is the entry to go before, one further when moving down.
    pub fn move_entry(&self, from: usize, to: usize) -> Result<(), String> {
        let before = if from < to { to + 1 } else { to };
        cmd(
            self.inner.deck(),
            "playlist-move",
            &[&from.to_string(), &before.to_string()],
        )
    }

    pub fn play_index(&self, index: usize) {
        self.inner.skip_to(Some(index as i64), |deck| {
            let _ = deck.set_property("playlist-pos", index as i64);
        });
    }

    pub fn set_paused(&self, paused: bool) {
        self.inner.set_paused(paused);
    }

    /// Skipping also resumes, as in other players.
    pub fn next(&self) {
        let inner = &self.inner;
        inner.skip_to(inner.neighbour(inner.active(), 1), |deck| {
            let _ = cmd(deck, "playlist-next", &["weak"]);
        });
    }

    pub fn previous(&self) {
        let inner = &self.inner;
        inner.skip_to(inner.neighbour(inner.active(), -1), |deck| {
            let _ = cmd(deck, "playlist-prev", &["weak"]);
        });
    }

    /// What mpv decodes for the current song: sample rate, channels, codec
    /// and the file's ReplayGain tags. The server does not report these.
    pub fn stream_info(&self) -> serde_json::Value {
        let deck = self.inner.deck();
        let int = |p: &str| deck.get_property::<i64>(p).ok();
        let text = |p: &str| deck.get_property::<String>(p).ok().filter(|s| !s.is_empty());
        // mpv matches tag names without regard to case, so FLAC's and
        // MP3's spellings both work.
        let tag = |key: &str| text(&format!("metadata/by-key/{key}"));
        serde_json::json!({
            "sampleRate": int("audio-params/samplerate"),
            "channels": int("audio-params/channel-count"),
            "codec": text("audio-codec-name"),
            "sampleFormat": text("audio-params/format"),
            "trackGain": tag("REPLAYGAIN_TRACK_GAIN"),
            "trackPeak": tag("REPLAYGAIN_TRACK_PEAK"),
            "albumGain": tag("REPLAYGAIN_ALBUM_GAIN"),
            "albumPeak": tag("REPLAYGAIN_ALBUM_PEAK"),
        })
    }

    pub fn position(&self) -> f64 {
        self.inner.deck().get_property::<f64>("time-pos").unwrap_or(0.0)
    }

    pub fn seek(&self, seconds: f64) {
        let _ = cmd(self.inner.deck(), "seek", &[&format!("{seconds:.3}"), "absolute"]);
    }

    /// 0.0 to 1.0. See `Inner::apply` for how it reaches mpv.
    pub fn set_volume(&self, volume: f64) {
        self.inner.mix.lock().unwrap().1 = volume.clamp(0.0, 1.0);
        self.inner.apply();
    }

    /// Seconds two songs overlap at a change of song; 0 turns it off.
    pub fn set_crossfade(&self, seconds: f64) {
        *self.inner.crossfade.lock().unwrap() = seconds.max(0.0);
    }

    /// Short fades on pause, play and skip.
    pub fn set_fades(&self, on: bool) {
        self.inner.fades.store(on, Ordering::Relaxed);
    }

    /// Whether the song after the current one may blend into it. The app
    /// says no within an album whose tracks run into each other.
    pub fn set_blend_next(&self, on: bool) {
        self.inner.blend_next.store(on, Ordering::Relaxed);
    }

    /// The sleep timer ran out: fades everything out over `seconds`, then
    /// pauses and puts the volume back for the next play.
    pub fn fade_to_sleep(&self, seconds: f64) {
        let inner = self.inner.clone();
        let run = inner.sleep_run.fetch_add(1, Ordering::SeqCst) + 1;
        std::thread::spawn(move || {
            let start = Instant::now();
            loop {
                if inner.sleep_run.load(Ordering::SeqCst) != run {
                    return;
                }
                let t = (start.elapsed().as_secs_f64() / seconds.max(0.01)).min(1.0);
                *inner.sleep.lock().unwrap() = 1.0 - t;
                inner.apply();
                if t >= 1.0 {
                    break;
                }
                std::thread::sleep(Duration::from_millis(30));
            }
            inner.interrupt();
            for deck in &inner.decks {
                let _ = deck.set_property("pause", true);
            }
            *inner.sleep.lock().unwrap() = 1.0;
            inner.apply();
        });
    }

    /// Stops a sleep fade and brings the volume back.
    pub fn cancel_sleep(&self) {
        self.inner.sleep_run.fetch_add(1, Ordering::SeqCst);
        *self.inner.sleep.lock().unwrap() = 1.0;
        self.inner.apply();
    }
}

impl Inner {
    fn active(&self) -> usize {
        self.active.load(Ordering::SeqCst)
    }

    fn deck(&self) -> &Mpv {
        &self.decks[self.active()]
    }

    fn emit(&self, event: PlayerEvent) {
        if let Some(emit) = self.emit.lock().unwrap().as_ref() {
            emit(event);
        }
    }

    /// Something is playing on the active deck: a song loaded and not paused.
    fn playing(&self) -> bool {
        let deck = self.deck();
        !deck.get_property::<bool>("pause").unwrap_or(true)
            && deck.get_property::<i64>("playlist-pos").unwrap_or(-1) >= 0
    }

    /// mpv's `volume` already follows a cubic curve (50 gives -18 dB), so
    /// the user's volume passes through linearly. A fade is a factor on the
    /// amplitude, which is the cube of mpv's volume; its cube root goes in.
    fn apply(&self) {
        let (gain, volume) = *self.mix.lock().unwrap();
        let sleep = *self.sleep.lock().unwrap();
        for (deck, g) in self.decks.iter().zip(gain) {
            let _ = deck.set_property("volume", volume * (g * sleep).clamp(0.0, 1.0).cbrt() * 100.0);
        }
    }

    fn set_gain(&self, k: usize, g: f64) {
        self.mix.lock().unwrap().0[k] = g;
        self.apply();
    }

    fn gain(&self, k: usize) -> f64 {
        self.mix.lock().unwrap().0[k]
    }

    /// Stops what a ramp is doing for an earlier action. A crossfade that
    /// was running ends at once: the old song stops and the new one plays
    /// at full volume.
    fn interrupt(&self) -> u64 {
        let generation = self.generation.fetch_add(1, Ordering::SeqCst) + 1;
        if self.fading.swap(false, Ordering::SeqCst) {
            let old = 1 - self.active();
            let _ = cmd(&self.decks[old], "stop", &[]);
            self.set_gain(old, 1.0);
            self.set_gain(self.active(), 1.0);
        }
        generation
    }

    /// Runs `step(t)` for t from 0 to 1 over `seconds` on its own thread,
    /// then `done` unless another action came first.
    fn ramp(
        self: &Arc<Self>,
        generation: u64,
        seconds: f64,
        step: impl Fn(&Inner, f64) + Send + 'static,
        done: impl FnOnce(&Inner) + Send + 'static,
    ) {
        let inner = self.clone();
        std::thread::spawn(move || {
            let start = Instant::now();
            loop {
                if inner.generation.load(Ordering::SeqCst) != generation {
                    return;
                }
                let t = (start.elapsed().as_secs_f64() / seconds).min(1.0);
                step(&inner, t);
                if t >= 1.0 {
                    break;
                }
                std::thread::sleep(Duration::from_millis(15));
            }
            done(&inner);
        });
    }

    fn set_paused(self: &Arc<Self>, paused: bool) {
        let generation = self.interrupt();
        let k = self.active();
        let deck = &self.decks[k];
        if !self.fades.load(Ordering::Relaxed) {
            self.set_gain(k, 1.0);
            let _ = deck.set_property("pause", paused);
            return;
        }
        let from = self.gain(k);
        if paused {
            // The button turns at once; mpv pauses when the sound is gone.
            self.emit(PlayerEvent::Paused(true));
            self.ramp(
                generation,
                PAUSE_FADE * from,
                move |inner, t| inner.set_gain(k, from * (1.0 - t)),
                move |inner| {
                    let _ = inner.decks[k].set_property("pause", true);
                },
            );
        } else {
            if deck.get_property::<bool>("pause").unwrap_or(false) {
                self.set_gain(k, 0.0);
                let _ = deck.set_property("pause", false);
            } else {
                // Play pressed while the pause was still fading: mpv never
                // paused, so it says nothing; the app hears it here.
                self.emit(PlayerEvent::Paused(false));
            }
            let from = self.gain(k);
            self.ramp(
                generation,
                PLAY_FADE * (1.0 - from),
                move |inner, t| inner.set_gain(k, from + (1.0 - from) * t),
                |_| {},
            );
        }
    }

    /// A skip to `target`: blended when fades are on and something plays,
    /// otherwise `plain` does it on the active deck. Skips resume.
    fn skip_to(self: &Arc<Self>, target: Option<i64>, plain: impl FnOnce(&Mpv)) {
        if let Some(target) = target
            && self.fades.load(Ordering::Relaxed)
            && self.deck().get_property::<i64>("playlist-pos").unwrap_or(-1) >= 0
        {
            let urls = self.playlist(self.active());
            self.blend_into(&urls, target, SKIP_FADE);
            return;
        }
        self.interrupt();
        let k = self.active();
        self.set_gain(k, 1.0);
        plain(&self.decks[k]);
        let _ = self.decks[k].set_property("pause", false);
    }

    /// The index `step` away from the current one, wrapping round when the
    /// whole queue repeats.
    fn neighbour(&self, k: usize, step: i64) -> Option<i64> {
        let deck = &self.decks[k];
        let pos = deck.get_property::<i64>("playlist-pos").ok().filter(|p| *p >= 0)?;
        let count = deck.get_property::<i64>("playlist-count").unwrap_or(0);
        let wrap = deck.get_property::<String>("loop-playlist").is_ok_and(|l| l == "inf");
        let to = pos + step;
        match to {
            _ if (0..count).contains(&to) => Some(to),
            _ if wrap && count > 0 => Some(to.rem_euclid(count)),
            _ => None,
        }
    }

    /// The files in a deck's playlist, in order.
    fn playlist(&self, k: usize) -> Vec<String> {
        let json: String = self.decks[k].get_property("playlist").unwrap_or_default();
        serde_json::from_str::<Vec<serde_json::Value>>(&json)
            .unwrap_or_default()
            .iter()
            .filter_map(|e| e["filename"].as_str().map(str::to_string))
            .collect()
    }

    /// Loads `urls` into the other deck at `target` and fades it in over
    /// `seconds` while the active deck fades out. The other deck becomes the
    /// active one at once, so the app follows the new song.
    fn blend_into(self: &Arc<Self>, urls: &[String], target: i64, seconds: f64) {
        let generation = self.interrupt();
        let old = self.active();
        let new = 1 - old;
        let deck = &self.decks[new];
        self.set_gain(new, 0.0);
        self.expect[new].store(target, Ordering::SeqCst);
        self.active.store(new, Ordering::SeqCst);
        self.fading.store(true, Ordering::SeqCst);
        let _ = cmd(deck, "stop", &[]);
        for url in urls {
            let _ = cmd(deck, "loadfile", &[url, "append"]);
        }
        let _ = deck.set_property("playlist-pos", target);
        let _ = deck.set_property("pause", false);

        let inner = self.clone();
        std::thread::spawn(move || {
            let deck = &inner.decks[new];
            let start = Instant::now();
            let started = loop {
                let pos = deck.get_property::<f64>("time-pos").unwrap_or(0.0);
                if pos > 0.02 && !deck.get_property::<bool>("paused-for-cache").unwrap_or(false) {
                    break true;
                }
                if start.elapsed() > START_TIMEOUT || inner.generation.load(Ordering::SeqCst) != generation {
                    break false;
                }
                std::thread::sleep(Duration::from_millis(10));
            };
            // mpv reports a property only when it changed since its last
            // report; if this deck last stood at the same index, the app
            // hears of the new song here.
            let unannounced = inner.expect[new].swap(-1, Ordering::SeqCst) == target;
            if started {
                if unannounced {
                    inner.emit(PlayerEvent::Index(target));
                }
                // The deck's own report of playing came while it was held
                // back; a skip from pause has to reach the app.
                inner.emit(PlayerEvent::Paused(false));
            }
            if inner.generation.load(Ordering::SeqCst) != generation {
                return;
            }
            if !started {
                // The new song would not start: the old deck plays on and
                // moves to the next song itself.
                inner.fading.store(false, Ordering::SeqCst);
                inner.active.store(old, Ordering::SeqCst);
                let _ = cmd(deck, "stop", &[]);
                inner.set_gain(old, 1.0);
                inner.set_gain(new, 1.0);
                return;
            }
            let from = inner.gain(old);
            // Equal power: the two together sound as loud as one.
            inner.ramp(
                generation,
                seconds,
                move |inner, t| {
                    let mut mix = inner.mix.lock().unwrap();
                    mix.0[old] = from * (t * FRAC_PI_2).cos();
                    mix.0[new] = (t * FRAC_PI_2).sin();
                    drop(mix);
                    inner.apply();
                },
                move |inner| {
                    if inner.fading.swap(false, Ordering::SeqCst) {
                        let _ = cmd(&inner.decks[old], "stop", &[]);
                        inner.set_gain(old, 1.0);
                    }
                },
            );
        });
    }

    /// Starts the crossfade into the next song when the current one is
    /// that close to its end.
    fn maybe_crossfade(self: &Arc<Self>, k: usize, position: f64) {
        let seconds = *self.crossfade.lock().unwrap();
        if seconds <= 0.0 || self.fading.load(Ordering::SeqCst) || !self.blend_next.load(Ordering::Relaxed) {
            return;
        }
        let deck = &self.decks[k];
        let duration = deck.get_property::<f64>("duration").unwrap_or(0.0);
        let left = duration - position;
        if duration < seconds * 2.0 + 1.0 || left > seconds || left < 0.3 {
            return;
        }
        if deck.get_property::<bool>("pause").unwrap_or(true)
            || deck.get_property::<String>("loop-file").is_ok_and(|l| l == "inf")
        {
            return;
        }
        if let Some(next) = self.neighbour(k, 1) {
            let urls = self.playlist(k);
            self.blend_into(&urls, next, left.min(seconds));
        }
    }

    fn events(self: Arc<Self>, k: usize) {
        let mpv = self.decks[k].clone();
        let observe = [
            ("pause", Format::Flag),
            ("duration", Format::Double),
            ("playlist-pos", Format::Int64),
            ("idle-active", Format::Flag),
        ];
        for (id, (name, format)) in observe.iter().enumerate() {
            if let Err(e) = mpv.observe_property(name, *format, id as u64) {
                self.forward(k, PlayerEvent::Error(format!("observe {name}: {e}")));
            }
        }
        // The position is polled instead of observed: mpv reports it on
        // every audio frame, far more often than the UI needs.
        let mut last_poll = Instant::now();
        loop {
            if let Some(Ok(event)) = mpv.wait_event(0.1) {
                let event = match event {
                    Event::PropertyChange { name, change, .. } => match (name, change) {
                        ("pause", PropertyData::Flag(p)) => Some(PlayerEvent::Paused(p)),
                        ("duration", PropertyData::Double(d)) => Some(PlayerEvent::Duration(d)),
                        ("playlist-pos", PropertyData::Int64(i)) => Some(PlayerEvent::Index(i)),
                        ("idle-active", PropertyData::Flag(i)) => Some(PlayerEvent::Idle(i)),
                        _ => None,
                    },
                    Event::PlaybackRestart => Some(PlayerEvent::Seeked),
                    Event::EndFile(reason) if reason == mpv_end_file_reason::Error => {
                        Some(PlayerEvent::Error("mpv could not play the track".into()))
                    }
                    Event::Shutdown => return,
                    _ => None,
                };
                if let Some(event) = event {
                    self.forward(k, event);
                }
            }
            if last_poll.elapsed() >= Duration::from_millis(200) {
                last_poll = Instant::now();
                if self.active() == k
                    && let Ok(pos) = mpv.get_property::<f64>("time-pos")
                {
                    self.forward(k, PlayerEvent::Position(pos));
                    self.maybe_crossfade(k, pos);
                }
            }
        }
    }

    /// Passes on events of the active deck. A deck loading a queue for a
    /// crossfade holds them back until it reaches its song.
    fn forward(&self, k: usize, event: PlayerEvent) {
        if self.active() != k {
            return;
        }
        let expect = self.expect[k].load(Ordering::SeqCst);
        if expect >= 0 {
            match event {
                PlayerEvent::Index(i) if i == expect => {
                    if self.expect[k]
                        .compare_exchange(expect, -1, Ordering::SeqCst, Ordering::SeqCst)
                        .is_err()
                    {
                        return;
                    }
                }
                _ => return,
            }
        }
        self.emit(event);
    }
}

/// mpv's `af` for the equalizer: ffmpeg peaking filters, an octave wide.
fn equalizer_filter(gains: &[f64]) -> String {
    let gains: Vec<f64> = gains.iter().map(|g| g.clamp(-12.0, 12.0)).collect();
    if gains.iter().all(|g| g.abs() < 0.05) {
        return String::new();
    }
    let mut parts = Vec::new();
    // A boost would clip a song mastered to full scale, so everything goes
    // down by the largest boost first.
    let headroom = gains.iter().copied().fold(0.0, f64::max);
    if headroom > 0.0 {
        parts.push(format!("volume=volume={:.1}dB", -headroom));
    }
    for (f, g) in EQ_BANDS.iter().zip(&gains) {
        if g.abs() >= 0.05 {
            parts.push(format!("equalizer=f={f}:t=o:w=1:g={g:.1}"));
        }
    }
    format!("lavfi=[{}]", parts.join(","))
}

fn cmd(deck: &Mpv, name: &str, args: &[&str]) -> Result<(), String> {
    deck.command(name, args).map_err(|e| format!("mpv {name}: {e}"))
}

/// mpv lists most outputs twice, through PipeWire and through ALSA. Where
/// PipeWire is there, its entries are the ones to pick; names that repeat
/// are shown once.
fn tidy_devices(all: Vec<(String, String)>) -> Vec<(String, String)> {
    let pipewire = all.iter().any(|(n, _)| n.starts_with("pipewire/"));
    let mut seen = std::collections::HashSet::new();
    all.into_iter()
        .filter(|(n, _)| n == "auto" || !pipewire || n.starts_with("pipewire"))
        .filter(|(_, d)| seen.insert(d.clone()))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::{Player, PlayerEvent, equalizer_filter, tidy_devices};
    use std::sync::mpsc;
    use std::time::{Duration, Instant};

    /// A mono 16-bit WAV of a sine tone.
    fn tone(path: &std::path::Path, seconds: f64, hz: f64) {
        let rate = 44100u32;
        let samples: Vec<i16> = (0..(seconds * rate as f64) as usize)
            .map(|i| ((i as f64 * hz * std::f64::consts::TAU / rate as f64).sin() * 8000.0) as i16)
            .collect();
        let data = samples.len() as u32 * 2;
        let mut wav = Vec::new();
        wav.extend_from_slice(b"RIFF");
        wav.extend_from_slice(&(36 + data).to_le_bytes());
        wav.extend_from_slice(b"WAVEfmt ");
        for v in [16u32, 1 | (1 << 16), rate, rate * 2, 2 | (16 << 16)] {
            wav.extend_from_slice(&v.to_le_bytes());
        }
        wav.extend_from_slice(b"data");
        wav.extend_from_slice(&data.to_le_bytes());
        for s in samples {
            wav.extend_from_slice(&s.to_le_bytes());
        }
        std::fs::write(path, wav).unwrap();
    }

    /// Plays two 6 s tones with a 2 s crossfade into mpv's null output, so
    /// nothing is heard: `PRISM_AO=null cargo test -- --ignored crossfade`.
    #[test]
    #[ignore = "plays through mpv in real time, about 10 s"]
    fn crossfades_into_the_next_song() {
        assert_eq!(
            std::env::var("PRISM_AO").as_deref(),
            Ok("null"),
            "run with PRISM_AO=null"
        );
        let dir = std::env::temp_dir().join(format!("prism-crossfade-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let (a, b) = (dir.join("a.wav"), dir.join("b.wav"));
        tone(&a, 6.0, 440.0);
        tone(&b, 6.0, 660.0);

        let player = Player::new(false, "no", "auto").unwrap();
        let (tx, rx) = mpsc::channel();
        player.spawn_events(move |e| {
            let _ = tx.send(e);
        });
        player.set_volume(1.0);
        player.set_crossfade(2.0);
        let urls = [a, b].map(|p| p.to_string_lossy().into_owned());
        player.load(&urls, 0, false).unwrap();

        let start = Instant::now();
        let mut switched = None;
        let mut overlap = false;
        while start.elapsed() < Duration::from_secs(9) {
            while let Ok(e) = rx.try_recv() {
                if matches!(e, PlayerEvent::Index(1)) && switched.is_none() {
                    switched = Some(start.elapsed().as_secs_f64());
                }
            }
            let (gain, _) = *player.inner.mix.lock().unwrap();
            overlap |= gain.iter().all(|g| (0.3..0.95).contains(g));
            std::thread::sleep(Duration::from_millis(20));
        }
        let switched = switched.expect("the app never heard of the second song");
        assert!(
            (3.5..4.8).contains(&switched),
            "second song announced at {switched:.2} s"
        );
        assert!(overlap, "the two songs never played together");
        let inner = &player.inner;
        assert_eq!(inner.active(), 1);
        assert!(!inner.fading.load(std::sync::atomic::Ordering::SeqCst));
        assert_eq!(inner.decks[0].get_property::<i64>("playlist-pos").unwrap_or(-1), -1);
        assert_eq!(inner.mix.lock().unwrap().0, [1.0, 1.0]);
        let _ = std::fs::remove_dir_all(dir);
    }

    /// A paused song reports the pause at once and pauses when faded out.
    #[test]
    #[ignore = "plays through mpv in real time"]
    fn pause_fades_out_first() {
        assert_eq!(
            std::env::var("PRISM_AO").as_deref(),
            Ok("null"),
            "run with PRISM_AO=null"
        );
        let dir = std::env::temp_dir().join(format!("prism-fade-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let a = dir.join("a.wav");
        tone(&a, 6.0, 440.0);
        let player = Player::new(false, "no", "auto").unwrap();
        let (tx, rx) = mpsc::channel();
        player.spawn_events(move |e| {
            let _ = tx.send(e);
        });
        player.set_fades(true);
        player.load(&[a.to_string_lossy().into_owned()], 0, false).unwrap();
        std::thread::sleep(Duration::from_millis(800));
        while rx.try_recv().is_ok() {}

        player.set_paused(true);
        let deck = player.inner.decks[player.inner.active()].clone();
        assert!(matches!(
            rx.recv_timeout(Duration::from_millis(50)),
            Ok(PlayerEvent::Paused(true))
        ));
        assert!(!deck.get_property::<bool>("pause").unwrap(), "paused before the fade");
        std::thread::sleep(Duration::from_millis(500));
        assert!(deck.get_property::<bool>("pause").unwrap(), "never paused");

        player.set_paused(false);
        std::thread::sleep(Duration::from_millis(600));
        assert!(!deck.get_property::<bool>("pause").unwrap());
        assert_eq!(player.inner.mix.lock().unwrap().0[player.inner.active()], 1.0);
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn equalizer_filter_leaves_headroom_for_boosts() {
        assert_eq!(equalizer_filter(&[0.0; 10]), "");
        let mut gains = [0.0; 10];
        gains[0] = 6.0;
        gains[9] = -20.0;
        assert_eq!(
            equalizer_filter(&gains),
            "lavfi=[volume=volume=-6.0dB,equalizer=f=31:t=o:w=1:g=6.0,equalizer=f=16000:t=o:w=1:g=-12.0]"
        );
    }

    #[test]
    #[ignore = "plays through mpv in real time"]
    fn equalizer_applies_while_playing() {
        assert_eq!(
            std::env::var("PRISM_AO").as_deref(),
            Ok("null"),
            "run with PRISM_AO=null"
        );
        let dir = std::env::temp_dir().join(format!("prism-eq-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let a = dir.join("a.wav");
        tone(&a, 6.0, 440.0);
        let player = Player::new(false, "no", "auto").unwrap();
        player.load(&[a.to_string_lossy().into_owned()], 0, false).unwrap();
        std::thread::sleep(Duration::from_millis(600));
        let mut gains = [0.0; 10];
        gains[2] = 4.0;
        player.set_equalizer(&gains);
        let deck = player.inner.decks[player.inner.active()].clone();
        let at = deck.get_property::<f64>("time-pos").unwrap();
        std::thread::sleep(Duration::from_millis(800));
        assert!(
            deck.get_property::<f64>("time-pos").unwrap() > at + 0.4,
            "stopped playing"
        );
        let af = deck.get_property::<String>("af").unwrap();
        assert!(af.contains("equalizer"), "no filter: {af}");
        player.set_equalizer(&[0.0; 10]);
        assert!(!deck.get_property::<String>("af").unwrap().contains("equalizer"));
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    #[ignore = "plays through mpv in real time"]
    fn sleep_fades_out_then_pauses() {
        assert_eq!(
            std::env::var("PRISM_AO").as_deref(),
            Ok("null"),
            "run with PRISM_AO=null"
        );
        let dir = std::env::temp_dir().join(format!("prism-sleep-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let a = dir.join("a.wav");
        tone(&a, 6.0, 440.0);
        let player = Player::new(false, "no", "auto").unwrap();
        player.set_volume(0.8);
        player.load(&[a.to_string_lossy().into_owned()], 0, false).unwrap();
        std::thread::sleep(Duration::from_millis(800));
        let deck = player.inner.decks[player.inner.active()].clone();

        player.fade_to_sleep(1.0);
        std::thread::sleep(Duration::from_millis(500));
        let half = deck.get_property::<f64>("volume").unwrap();
        assert!(half > 1.0 && half < 79.0, "not fading: volume {half}");
        assert!(
            !deck.get_property::<bool>("pause").unwrap(),
            "paused before the fade ended"
        );
        std::thread::sleep(Duration::from_millis(800));
        assert!(deck.get_property::<bool>("pause").unwrap(), "never paused");
        let back = deck.get_property::<f64>("volume").unwrap();
        assert!((back - 80.0).abs() < 0.5, "volume not restored: {back}");

        // A cancelled fade gives the volume back at once.
        player.set_paused(false);
        std::thread::sleep(Duration::from_millis(600));
        player.fade_to_sleep(2.0);
        std::thread::sleep(Duration::from_millis(500));
        player.cancel_sleep();
        std::thread::sleep(Duration::from_millis(100));
        assert!((deck.get_property::<f64>("volume").unwrap() - 80.0).abs() < 0.5);
        std::thread::sleep(Duration::from_millis(2000));
        assert!(!deck.get_property::<bool>("pause").unwrap(), "paused after the cancel");
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn lists_each_output_once_preferring_pipewire() {
        let d = |n: &str, desc: &str| (n.to_string(), desc.to_string());
        let got = tidy_devices(vec![
            d("auto", "Autoselect device"),
            d("pipewire", "Default (pipewire)"),
            d("pipewire/hdmi", "HDMI"),
            d("pipewire/hdmi-2", "HDMI"),
            d("alsa/hdmi", "HDMI"),
            d("alsa/default", "Default (alsa)"),
        ]);
        let names: Vec<_> = got.iter().map(|(n, _)| n.as_str()).collect();
        assert_eq!(names, vec!["auto", "pipewire", "pipewire/hdmi"]);
    }
}
