//! What the server hears about playback: now playing, plays (scrobbles) and
//! the saved play queue. Pure state, no I/O, so the rules are testable.

use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, PartialEq)]
pub enum Report {
    NowPlaying {
        id: String,
        started_ms: u64,
    },
    Scrobble {
        id: String,
        started_ms: u64,
    },
    SaveQueue {
        ids: Vec<String>,
        current: String,
        position_ms: u64,
    },
}

/// A song counts as played after half its length or four minutes, the rule
/// Last.fm and ListenBrainz use.
const PLAY_AFTER_SECS: f64 = 240.0;
/// The web player saves this often while playing; the Discord presence
/// service reads the saved queue to notice a pause.
const SAVE_EVERY_SECS: f64 = 5.0;
/// Position steps longer than this are seeks, not listening.
const MAX_STEP_SECS: f64 = 1.5;

#[derive(Debug, Default)]
pub struct Session {
    ids: Vec<String>,
    index: Option<usize>,
    duration: f64,
    paused: bool,
    last_position: Option<f64>,
    /// Seconds actually listened to in the current song.
    listened: f64,
    scrobbled: bool,
    started_ms: u64,
    /// Listening time since the last save.
    since_save: f64,
    position: f64,
    /// A seek happened; save once the new position is known.
    save_pending: bool,
    /// The server heard "now playing" for the current song. A song that
    /// starts paused (the queue restored at startup) waits until it really
    /// plays: Next on a paused song unpauses first, and that song must not
    /// count as playing.
    announced: bool,
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

impl Session {
    pub fn set_queue(&mut self, ids: Vec<String>) {
        self.ids = ids;
        self.index = None;
    }

    /// The same songs in a new order (shuffle on or off): the playing song
    /// is now at `index` and keeps its listening time.
    pub fn reorder(&mut self, ids: Vec<String>, index: usize) {
        self.ids = ids;
        self.index = Some(index);
    }

    pub fn current_id(&self) -> Option<&str> {
        self.index.and_then(|i| self.ids.get(i)).map(String::as_str)
    }

    pub fn on_index(&mut self, index: i64, now: u64) -> Vec<Report> {
        let index = usize::try_from(index).ok().filter(|i| *i < self.ids.len());
        if index == self.index {
            return vec![];
        }
        // Same song at a new place (the queue was reordered): not a new play.
        let id_at = |i: Option<usize>| i.and_then(|i| self.ids.get(i)).cloned();
        if index.is_some() && id_at(index) == self.current_id().map(str::to_string) {
            self.index = index;
            return vec![];
        }
        self.index = index;
        self.listened = 0.0;
        self.scrobbled = false;
        self.last_position = None;
        self.position = 0.0;
        self.duration = 0.0;
        self.started_ms = now;
        self.announced = false;
        if self.paused {
            return vec![];
        }
        self.announce(now)
    }

    fn announce(&mut self, now: u64) -> Vec<Report> {
        let Some(id) = self.current_id().map(str::to_string) else {
            return vec![];
        };
        self.announced = true;
        self.started_ms = now;
        vec![Report::NowPlaying { id, started_ms: now }, self.save()]
    }

    pub fn on_duration(&mut self, duration: f64) {
        self.duration = duration;
    }

    pub fn on_paused(&mut self, paused: bool) -> Vec<Report> {
        if paused == self.paused {
            return vec![];
        }
        self.paused = paused;
        self.last_position = None;
        if !paused && !self.announced {
            return vec![];
        }
        self.reports_if_playing_something(|s| vec![s.save()])
    }

    pub fn on_seeked(&mut self) -> Vec<Report> {
        self.last_position = None;
        // mpv reports the start of every track as a seek too; the track
        // change already saved. A real seek is reported before the new
        // position arrives, so the save waits for it.
        if self.position >= 0.5 && self.current_id().is_some() {
            self.save_pending = true;
        }
        vec![]
    }

    pub fn on_position(&mut self, position: f64) -> Vec<Report> {
        let previous = self.position;
        self.position = position;
        // Repeat one: mpv jumps from the end back to the start of the same
        // file. Each pass is a play of its own.
        if self.duration > 0.0 && previous > self.duration - 3.0 && position < 1.5 && self.current_id().is_some() {
            self.listened = 0.0;
            self.scrobbled = false;
            self.last_position = None;
            self.started_ms = now_ms();
            let id = self.current_id().unwrap_or_default().to_string();
            return vec![Report::NowPlaying {
                id,
                started_ms: self.started_ms,
            }];
        }
        let mut out = vec![];
        if !self.paused && !self.announced && self.current_id().is_some() {
            out = self.announce(now_ms());
        }
        let step = self.last_position.map(|last| position - last);
        self.last_position = Some(position);
        if self.save_pending && self.index.is_some() {
            self.save_pending = false;
            out.push(self.save());
        }
        if self.paused || self.index.is_none() {
            return out;
        }
        if let Some(step) = step.filter(|s| *s > 0.0 && *s <= MAX_STEP_SECS) {
            self.listened += step;
            self.since_save += step;
        }
        if !self.scrobbled && self.duration > 0.0 && self.listened >= (self.duration * 0.5).min(PLAY_AFTER_SECS) {
            self.scrobbled = true;
            if let Some(id) = self.current_id() {
                out.push(Report::Scrobble {
                    id: id.to_string(),
                    started_ms: self.started_ms,
                });
            }
        }
        if self.since_save >= SAVE_EVERY_SECS {
            out.push(self.save());
        }
        out
    }

    fn reports_if_playing_something(&mut self, f: impl FnOnce(&mut Self) -> Vec<Report>) -> Vec<Report> {
        if self.current_id().is_some() { f(self) } else { vec![] }
    }

    fn save(&mut self) -> Report {
        self.since_save = 0.0;
        Report::SaveQueue {
            ids: self.ids.clone(),
            current: self.current_id().unwrap_or_default().to_string(),
            position_ms: (self.position.max(0.0) * 1000.0) as u64,
        }
    }

    pub fn now() -> u64 {
        now_ms()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn session() -> Session {
        let mut s = Session::default();
        s.set_queue(vec!["a".into(), "b".into()]);
        s
    }

    fn play(s: &mut Session, from: f64, to: f64) -> Vec<Report> {
        let mut out = vec![];
        let mut t = from;
        while t <= to {
            out.extend(s.on_position(t));
            t += 0.2;
        }
        out
    }

    #[test]
    fn new_track_reports_now_playing_and_saves() {
        let mut s = session();
        let r = s.on_index(0, 1000);
        assert_eq!(
            r[0],
            Report::NowPlaying {
                id: "a".into(),
                started_ms: 1000
            }
        );
        assert!(matches!(r[1], Report::SaveQueue { ref current, .. } if current == "a"));
    }

    #[test]
    fn restored_queue_stays_quiet_until_play() {
        let mut s = session();
        assert!(s.on_paused(true).is_empty());
        assert!(s.on_index(1, 1000).is_empty());
        s.on_duration(200.0);
        assert!(s.on_seeked().is_empty());
        assert!(play(&mut s, 80.0, 90.0).is_empty());
        assert!(s.on_paused(false).is_empty());
        let r = s.on_position(90.2);
        assert!(matches!(r[0], Report::NowPlaying { ref id, .. } if id == "b"));
        assert!(
            matches!(r[1], Report::SaveQueue { ref current, position_ms, .. } if current == "b" && position_ms >= 90_000)
        );
        // Pausing again is an ordinary pause: one save, no second announce.
        let r = s.on_paused(true);
        assert_eq!(r.len(), 1);
        assert!(matches!(r[0], Report::SaveQueue { .. }));
    }

    #[test]
    fn next_on_a_restored_song_announces_only_the_next() {
        let mut s = session();
        s.on_paused(true);
        s.on_index(0, 1000);
        assert!(s.on_paused(false).is_empty());
        let r = s.on_index(1, 2000);
        assert_eq!(
            r[0],
            Report::NowPlaying {
                id: "b".into(),
                started_ms: 2000
            }
        );
        assert!(s.on_position(0.2).is_empty());
    }

    #[test]
    fn scrobbles_once_after_half_the_track() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(60.0);
        let before = play(&mut s, 0.0, 29.0);
        assert!(!before.iter().any(|r| matches!(r, Report::Scrobble { .. })));
        let after = play(&mut s, 29.2, 50.0);
        assert_eq!(after.iter().filter(|r| matches!(r, Report::Scrobble { .. })).count(), 1);
    }

    #[test]
    fn long_tracks_scrobble_after_four_minutes() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(1200.0);
        let r = play(&mut s, 0.0, 241.0);
        assert_eq!(r.iter().filter(|r| matches!(r, Report::Scrobble { .. })).count(), 1);
    }

    #[test]
    fn seeking_ahead_does_not_count_as_listening() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(60.0);
        play(&mut s, 0.0, 5.0);
        let r = play(&mut s, 55.0, 59.0);
        assert!(!r.iter().any(|r| matches!(r, Report::Scrobble { .. })));
    }

    #[test]
    fn paused_time_does_not_count() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(60.0);
        s.on_paused(true);
        let r = play(&mut s, 0.0, 40.0);
        assert!(!r.iter().any(|r| matches!(r, Report::Scrobble { .. })));
    }

    #[test]
    fn saves_every_five_seconds_and_on_pause() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(300.0);
        let r = play(&mut s, 0.0, 11.0);
        assert_eq!(r.iter().filter(|r| matches!(r, Report::SaveQueue { .. })).count(), 2);
        let p = s.on_paused(true);
        assert!(matches!(p[0], Report::SaveQueue { position_ms, .. } if position_ms >= 10_000));
    }

    #[test]
    fn seek_saves_the_new_position() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(300.0);
        play(&mut s, 0.0, 3.0);
        assert!(s.on_seeked().is_empty());
        let r = s.on_position(150.0);
        assert!(matches!(r[0], Report::SaveQueue { position_ms, .. } if position_ms == 150_000));
    }

    #[test]
    fn reordering_keeps_the_current_play() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(100.0);
        play(&mut s, 0.0, 20.0);
        s.reorder(vec!["b".into(), "a".into()], 1);
        assert!(s.on_index(1, 0).is_empty());
        // The 20 s already listened still count: 30 more reach half.
        let r = play(&mut s, 20.2, 50.6);
        assert_eq!(r.iter().filter(|r| matches!(r, Report::Scrobble { .. })).count(), 1);
    }

    #[test]
    fn repeat_one_counts_each_pass() {
        let mut s = session();
        s.on_index(0, 0);
        s.on_duration(60.0);
        let first = play(&mut s, 0.0, 59.6);
        assert_eq!(first.iter().filter(|r| matches!(r, Report::Scrobble { .. })).count(), 1);
        let restart = s.on_position(0.1);
        assert!(matches!(restart[0], Report::NowPlaying { .. }));
        let second = play(&mut s, 0.3, 40.0);
        assert_eq!(
            second.iter().filter(|r| matches!(r, Report::Scrobble { .. })).count(),
            1
        );
    }

    #[test]
    fn nothing_without_a_track() {
        let mut s = session();
        assert!(s.on_paused(true).is_empty());
        assert!(s.on_position(3.0).is_empty());
    }
}
