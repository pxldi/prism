//! What prism remembers between runs that is not a secret: volume, shuffle,
//! repeat and the page the queue came from. The queue itself and the
//! position live on the server (`savePlayQueue`), so they follow the account.

use std::path::PathBuf;

use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct State {
    pub volume: f64,
    pub shuffle: bool,
    /// "off", "all" or "one".
    pub repeat: String,
    /// `queue_source` of the last queue: an album or playlist id, "liked",
    /// or "search".
    pub source: String,
    /// mpv's ReplayGain mode: "album", "track" or "no".
    pub replaygain: String,
    /// mpv's audio device name; "auto" lets mpv pick.
    pub audio_device: String,
    /// Whether lyrics missing on the server are looked up on LRCLIB.
    pub lrclib: bool,
    /// Whether the window is translucent where KWin can blur behind it.
    pub translucent: bool,
    /// Whether similar songs follow when the queue runs out.
    pub autoplay: bool,
    /// The now-playing visualizer: "galaxy", "trapnation", "ncs" or "off".
    pub visualizer: String,
    /// Seconds two songs overlap at a change of song; 0 is off.
    pub crossfade: f64,
    /// Short fades on pause, play and skip.
    pub fades: bool,
    /// The sidebar shows only icons and covers.
    pub sidebar_collapsed: bool,
    /// A desktop notification when the song changes in the background.
    pub notifications: bool,
    /// An icon in the system tray.
    pub tray: bool,
    /// Closing the window keeps prism playing in the tray.
    pub close_to_tray: bool,
    /// The equalizer's gain in dB for each of its ten bands.
    pub equalizer: Vec<f64>,
    /// The layout: "floating" (islands and a capsule player) or "classic".
    pub look: String,
    /// The floating player's glass: "liquid" or "classic".
    pub pill_glass: String,
    /// What the floating player shows besides its fixed controls, when it
    /// has room: the mini player button, the sleep timer and the times.
    pub pill_mini: bool,
    pub pill_sleep: bool,
    pub pill_times: bool,
    /// The floating player's volume: "popup" over its icon, or "inline".
    pub pill_volume: String,
}

impl Default for State {
    fn default() -> Self {
        Self {
            volume: 0.7,
            shuffle: false,
            repeat: "off".into(),
            source: String::new(),
            replaygain: "album".into(),
            audio_device: "auto".into(),
            lrclib: true,
            translucent: true,
            autoplay: true,
            visualizer: "galaxy".into(),
            crossfade: 0.0,
            fades: true,
            sidebar_collapsed: false,
            notifications: true,
            tray: true,
            close_to_tray: false,
            equalizer: vec![0.0; 10],
            look: "floating".into(),
            pill_glass: "liquid".into(),
            pill_mini: true,
            pill_sleep: true,
            pill_times: true,
            pill_volume: "popup".into(),
        }
    }
}

/// `PRISM_STATE` points test runs at a file of their own, so they leave the
/// owner's volume alone.
fn path() -> Option<PathBuf> {
    if let Some(p) = std::env::var_os("PRISM_STATE") {
        return Some(PathBuf::from(p));
    }
    dirs::state_dir().map(|d| d.join("prism").join("state.json"))
}

pub fn load() -> State {
    let state: State = path()
        .and_then(|p| std::fs::read(p).ok())
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default();
    State {
        volume: if state.volume.is_finite() {
            state.volume.clamp(0.0, 1.0)
        } else {
            0.7
        },
        repeat: if ["off", "all", "one"].contains(&state.repeat.as_str()) {
            state.repeat
        } else {
            "off".into()
        },
        replaygain: if ["album", "track", "no"].contains(&state.replaygain.as_str()) {
            state.replaygain
        } else {
            "album".into()
        },
        visualizer: if ["galaxy", "trapnation", "ncs", "off"].contains(&state.visualizer.as_str()) {
            state.visualizer
        } else {
            "galaxy".into()
        },
        crossfade: if state.crossfade.is_finite() {
            state.crossfade.clamp(0.0, 12.0)
        } else {
            0.0
        },
        audio_device: if state.audio_device.is_empty() {
            "auto".into()
        } else {
            state.audio_device
        },
        look: if ["floating", "classic"].contains(&state.look.as_str()) {
            state.look
        } else {
            "floating".into()
        },
        pill_glass: if ["liquid", "classic"].contains(&state.pill_glass.as_str()) {
            state.pill_glass
        } else {
            "liquid".into()
        },
        pill_volume: if ["popup", "inline"].contains(&state.pill_volume.as_str()) {
            state.pill_volume
        } else {
            "popup".into()
        },
        ..state
    }
}

impl State {
    /// Writes to a temporary file first, so a crash mid-write cannot leave
    /// half a file behind.
    pub fn save(&self) {
        let Some(path) = path() else { return };
        let Ok(json) = serde_json::to_vec_pretty(self) else {
            return;
        };
        if let Some(dir) = path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let tmp = path.with_extension("json.tmp");
        if std::fs::write(&tmp, json).is_ok() {
            let _ = std::fs::rename(&tmp, &path);
        }
    }
}
