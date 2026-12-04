//! Playback through libmpv. mpv holds the whole queue as its playlist, so it
//! can play gaplessly and prefetch the next track itself.

use std::sync::Arc;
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

pub struct Player {
    mpv: Arc<Mpv>,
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
        Ok(Self { mpv: Arc::new(mpv) })
    }

    /// Starts the thread that turns mpv events into `PlayerEvent`s.
    pub fn spawn_events(&self, emit: impl Fn(PlayerEvent) + Send + 'static) {
        let mpv = self.mpv.clone();
        std::thread::spawn(move || {
            let observe = [
                ("pause", Format::Flag),
                ("duration", Format::Double),
                ("playlist-pos", Format::Int64),
                ("idle-active", Format::Flag),
            ];
            for (id, (name, format)) in observe.iter().enumerate() {
                if let Err(e) = mpv.observe_property(name, *format, id as u64) {
                    emit(PlayerEvent::Error(format!("observe {name}: {e}")));
                }
            }
            // The position is polled instead of observed: mpv reports it on
            // every audio frame, far more often than the UI needs.
            let mut last_poll = Instant::now();
            loop {
                if let Some(Ok(event)) = mpv.wait_event(0.1) {
                    match event {
                        Event::PropertyChange { name, change, .. } => match (name, change) {
                            ("pause", PropertyData::Flag(p)) => emit(PlayerEvent::Paused(p)),
                            ("duration", PropertyData::Double(d)) => emit(PlayerEvent::Duration(d)),
                            ("playlist-pos", PropertyData::Int64(i)) => emit(PlayerEvent::Index(i)),
                            ("idle-active", PropertyData::Flag(i)) => emit(PlayerEvent::Idle(i)),
                            _ => {}
                        },
                        Event::PlaybackRestart => emit(PlayerEvent::Seeked),
                        Event::EndFile(reason) if reason == mpv_end_file_reason::Error => {
                            emit(PlayerEvent::Error("mpv could not play the track".into()))
                        }
                        Event::Shutdown => return,
                        _ => {}
                    }
                }
                if last_poll.elapsed() >= Duration::from_millis(200) {
                    last_poll = Instant::now();
                    if let Ok(pos) = mpv.get_property::<f64>("time-pos") {
                        emit(PlayerEvent::Position(pos));
                    }
                }
            }
        });
    }

    /// Replaces the queue and starts playing at `start`, or stays paused
    /// there. The playlist is built completely before playback starts, so
    /// mpv's index never points at a track it is not playing.
    pub fn load(&self, urls: &[String], start: usize, paused: bool) -> Result<(), String> {
        if start >= urls.len() {
            return Err("empty queue".into());
        }
        self.cmd("stop", &[])?;
        for url in urls {
            self.cmd("loadfile", &[url, "append"])?;
        }
        self.mpv
            .set_property("playlist-pos", start as i64)
            .map_err(|e| e.to_string())?;
        self.mpv.set_property("pause", paused).map_err(|e| e.to_string())
    }

    /// Puts new tracks around the one playing, which keeps playing: `before`
    /// goes in front of it, `after` behind it. Its index ends up at
    /// `before.len()`.
    pub fn rebuild_around_current(&self, before: &[String], after: &[String]) -> Result<(), String> {
        // Clears everything except the file playing.
        self.cmd("playlist-clear", &[])?;
        for url in after {
            self.cmd("loadfile", &[url, "append"])?;
        }
        for (i, url) in before.iter().enumerate() {
            self.cmd("loadfile", &[url, "insert-at", &i.to_string()])?;
        }
        Ok(())
    }

    /// Puts tracks into the playlist starting at `at`, in order; the track
    /// playing keeps playing.
    pub fn insert_at(&self, urls: &[String], at: usize) -> Result<(), String> {
        for (i, url) in urls.iter().enumerate() {
            self.cmd("loadfile", &[url, "insert-at", &(at + i).to_string()])?;
        }
        Ok(())
    }

    /// "off", "all" (the queue) or "one" (the current track).
    pub fn set_repeat(&self, mode: &str) {
        let _ = self
            .mpv
            .set_property("loop-file", if mode == "one" { "inf" } else { "no" });
        let _ = self
            .mpv
            .set_property("loop-playlist", if mode == "all" { "inf" } else { "no" });
    }

    pub fn stop(&self) {
        let _ = self.cmd("stop", &[]);
    }

    pub fn set_replaygain(&self, mode: &str) {
        let _ = self.mpv.set_property("replaygain", mode);
    }

    pub fn set_audio_device(&self, name: &str) {
        let _ = self.mpv.set_property("audio-device", name);
        // The same name may stand for a new node: the visualizer's loopback
        // is rebuilt for a new output, and mpv would stay on the old one.
        let _ = self.mpv.command("ao-reload", &[]);
    }

    /// The outputs mpv can play to, as (name, description); "auto" first.
    pub fn audio_devices(&self) -> Vec<(String, String)> {
        let json: String = self.mpv.get_property("audio-device-list").unwrap_or_default();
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
        self.cmd("playlist-remove", &[&index.to_string()])
    }

    /// Moves the entry at `from` so it ends up at index `to`. mpv's own
    /// target is the entry to go before, one further when moving down.
    pub fn move_entry(&self, from: usize, to: usize) -> Result<(), String> {
        let before = if from < to { to + 1 } else { to };
        self.cmd("playlist-move", &[&from.to_string(), &before.to_string()])
    }

    pub fn play_index(&self, index: usize) {
        let _ = self.mpv.set_property("playlist-pos", index as i64);
        self.set_paused(false);
    }

    pub fn set_paused(&self, paused: bool) {
        let _ = self.mpv.set_property("pause", paused);
    }

    /// Skipping also resumes, as in other players.
    pub fn next(&self) {
        let _ = self.cmd("playlist-next", &["weak"]);
        self.set_paused(false);
    }

    pub fn previous(&self) {
        let _ = self.cmd("playlist-prev", &["weak"]);
        self.set_paused(false);
    }

    pub fn position(&self) -> f64 {
        self.mpv.get_property::<f64>("time-pos").unwrap_or(0.0)
    }

    pub fn seek(&self, seconds: f64) {
        let _ = self.cmd("seek", &[&format!("{seconds:.3}"), "absolute"]);
    }

    /// 0.0 to 1.0, passed on linearly: mpv already applies a cubic curve to
    /// its `volume` (measured: 50 gives -18 dB, 25 gives -36 dB), which is
    /// close to how loudness is heard. A second curve here made half the
    /// slider -54 dB.
    pub fn set_volume(&self, volume: f64) {
        let _ = self.mpv.set_property("volume", volume.clamp(0.0, 1.0) * 100.0);
    }

    fn cmd(&self, name: &str, args: &[&str]) -> Result<(), String> {
        self.mpv.command(name, args).map_err(|e| format!("mpv {name}: {e}"))
    }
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
    use super::tidy_devices;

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
