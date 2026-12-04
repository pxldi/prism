//! Stands in for MPRIS where there is no D-Bus session bus: the same types,
//! and a player that nobody can see or control. Media keys and the song
//! notification are left out there for now.

// Nothing sends commands here, so most variants are never built.
#![allow(dead_code)]

#[derive(Debug, Clone, Copy)]
pub enum Command {
    PlayPause,
    Play,
    Pause,
    Stop,
    Next,
    Previous,
    /// Relative, in seconds.
    SeekBy(f64),
    /// Absolute, in seconds.
    SeekTo(f64),
    /// 0.0 to 1.0
    Volume(f64),
    Shuffle(bool),
    /// "off", "all" or "one"
    Repeat(&'static str),
}

#[derive(Debug, Clone)]
pub enum Update {
    Status {
        playing: bool,
        has_track: bool,
    },
    Track {
        index: usize,
        title: String,
        artist: String,
        album: String,
        art: Option<String>,
        seconds: f64,
    },
    NoTrack,
    Position(f64),
    Seeked(f64),
    Volume(f64),
    Shuffle(bool),
    /// "off", "all" or "one"
    Repeat(String),
    Notify {
        title: String,
        artist: String,
        album: String,
        image: Option<String>,
    },
}

pub struct Mpris;

impl Mpris {
    pub fn spawn(_on_command: impl Fn(Command) + Send + Sync + 'static) -> Self {
        Self
    }

    pub fn send(&self, _update: Update) {}
}
