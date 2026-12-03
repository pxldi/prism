//! Lyrics for a song, found the way Feishin finds them: the server's synced
//! lyrics first, then its plain ones, then LRCLIB. Results, including "none
//! found", are cached on disk, so a song is looked up once (and a miss is
//! tried again after a week).

use std::path::PathBuf;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::subsonic::{Client, Song};

const RETRY_MISS_SECS: u64 = 7 * 24 * 3600;
const LRCLIB: &str = "https://lrclib.net/api";

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Lyrics {
    /// "server" or "lrclib"; empty when none were found.
    pub source: String,
    pub synced: bool,
    pub lines: Vec<Line>,
    /// When this was looked up, in seconds since the epoch.
    #[serde(default)]
    pub checked: u64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Line {
    /// Start in milliseconds; `None` for unsynced lyrics.
    pub ms: Option<u64>,
    pub text: String,
}

fn now_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn cache_path(song_id: &str) -> Option<PathBuf> {
    let name = format!("{:x}.json", md5::compute(song_id));
    dirs::cache_dir().map(|d| d.join("prism").join("lyrics").join(name))
}

/// Looks the song's lyrics up, from the cache when it can.
/// `lrclib = false` asks the server only.
pub fn find(client: &Client, song: &Song, lrclib: bool) -> Lyrics {
    let path = cache_path(&song.id);
    if let Some(cached) = path
        .as_ref()
        .and_then(|p| std::fs::read(p).ok())
        .and_then(|b| serde_json::from_slice::<Lyrics>(&b).ok())
        && (!cached.lines.is_empty() || (lrclib && now_secs().saturating_sub(cached.checked) < RETRY_MISS_SECS))
    {
        return cached;
    }
    let mut found = from_server(client, song)
        .or_else(|| if lrclib { from_lrclib(song) } else { None })
        .unwrap_or_default();
    found.checked = now_secs();
    if let Some(p) = path {
        if let Some(dir) = p.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        if let Ok(json) = serde_json::to_vec(&found) {
            let _ = std::fs::write(p, json);
        }
    }
    found
}

fn from_server(client: &Client, song: &Song) -> Option<Lyrics> {
    // OpenSubsonic songLyrics: structured, often synced.
    if let Ok(v) = client.raw("getLyricsBySongId", &[("id", &song.id)]) {
        let list = v.pointer("/lyricsList/structuredLyrics")?.as_array()?.clone();
        let best = list.iter().find(|l| l["synced"] == true).or_else(|| list.first());
        if let Some(l) = best {
            let synced = l["synced"] == true;
            let offset = l["offset"].as_i64().unwrap_or(0);
            let lines: Vec<Line> = l["line"]
                .as_array()
                .map(|lines| {
                    lines
                        .iter()
                        .map(|line| Line {
                            ms: synced
                                .then(|| line["start"].as_i64())
                                .flatten()
                                .map(|s| (s + offset).max(0) as u64),
                            text: line["value"].as_str().unwrap_or_default().to_string(),
                        })
                        .collect()
                })
                .unwrap_or_default();
            if !lines.is_empty() {
                return Some(Lyrics {
                    source: "server".into(),
                    synced,
                    lines,
                    checked: 0,
                });
            }
        }
    }
    // Plain Subsonic getLyrics, by artist and title.
    let v = client
        .raw("getLyrics", &[("artist", &song.artist), ("title", &song.title)])
        .ok()?;
    let text = v.pointer("/lyrics/value")?.as_str()?.trim().to_string();
    (!text.is_empty()).then(|| Lyrics {
        source: "server".into(),
        synced: false,
        lines: plain_lines(&text),
        checked: 0,
    })
}

fn http() -> Option<reqwest::blocking::Client> {
    reqwest::blocking::Client::builder()
        // LRCLIB asks clients to name themselves.
        .user_agent(concat!("prism/", env!("CARGO_PKG_VERSION"), " (Subsonic music player)"))
        .timeout(Duration::from_secs(10))
        .build()
        .ok()
}

/// The first named artist: "A feat. B" and "A & B" are listed under A.
fn main_artist(artist: &str) -> &str {
    let lower = artist.to_lowercase();
    let cut = [
        " feat. ",
        " feat ",
        " ft. ",
        " featuring ",
        " & ",
        ", ",
        " x ",
        " with ",
    ]
    .iter()
    .filter_map(|sep| lower.find(sep))
    .min()
    .unwrap_or(artist.len());
    artist[..cut].trim()
}

/// The title without "(feat. …)" or "[with …]".
fn bare_title(title: &str) -> &str {
    let lower = title.to_lowercase();
    let cut = ["(feat", "[feat", "(ft.", "[ft.", "(with ", "[with "]
        .iter()
        .filter_map(|tag| lower.find(tag))
        .min()
        .unwrap_or(title.len());
    title[..cut].trim()
}

fn from_lrclib(song: &Song) -> Option<Lyrics> {
    let http = http()?;
    let duration = song.duration.to_string();
    let artist = main_artist(&song.artist);
    let title = bare_title(&song.title);
    let exact = http
        .get(format!("{LRCLIB}/get"))
        .query(&[
            ("artist_name", artist),
            ("track_name", title),
            ("album_name", song.album.as_str()),
            ("duration", duration.as_str()),
        ])
        .send()
        .ok()
        .filter(|r| r.status().is_success())
        .and_then(|r| r.json::<Value>().ok());
    let record = exact.or_else(|| {
        // No exact match: search, and take the closest length, preferring
        // synced lyrics.
        let results = http
            .get(format!("{LRCLIB}/search"))
            .query(&[("artist_name", artist), ("track_name", title)])
            .send()
            .ok()?
            .json::<Vec<Value>>()
            .ok()?;
        results
            .into_iter()
            .filter(|r| (r["duration"].as_f64().unwrap_or(0.0) - song.duration as f64).abs() <= 4.0)
            .max_by_key(|r| (r["syncedLyrics"].is_string(), r["plainLyrics"].is_string()))
    })?;
    if let Some(lrc) = record["syncedLyrics"].as_str().filter(|s| !s.trim().is_empty()) {
        let lines = parse_lrc(lrc);
        if !lines.is_empty() {
            return Some(Lyrics {
                source: "lrclib".into(),
                synced: true,
                lines,
                checked: 0,
            });
        }
    }
    let plain = record["plainLyrics"].as_str()?.trim();
    (!plain.is_empty()).then(|| Lyrics {
        source: "lrclib".into(),
        synced: false,
        lines: plain_lines(plain),
        checked: 0,
    })
}

fn plain_lines(text: &str) -> Vec<Line> {
    text.lines()
        .map(|l| Line {
            ms: None,
            text: l.trim().to_string(),
        })
        .collect()
}

/// LRC: "[mm:ss.xx] text", where a line may carry several time tags.
fn parse_lrc(lrc: &str) -> Vec<Line> {
    let mut lines = Vec::new();
    for raw in lrc.lines() {
        let mut rest = raw.trim();
        let mut times = Vec::new();
        while let Some(end) = rest.strip_prefix('[').and_then(|r| r.find(']')) {
            let tag = &rest[1..=end];
            if let Some(ms) = parse_time(tag) {
                times.push(ms);
            }
            rest = rest[end + 2..].trim_start();
        }
        for ms in times {
            lines.push(Line {
                ms: Some(ms),
                text: rest.trim().to_string(),
            });
        }
    }
    lines.sort_by_key(|l| l.ms);
    lines
}

fn parse_time(tag: &str) -> Option<u64> {
    let (m, s) = tag.split_once(':')?;
    let minutes: u64 = m.trim().parse().ok()?;
    let seconds: f64 = s.trim().parse().ok()?;
    Some(minutes * 60_000 + (seconds * 1000.0).round() as u64)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_lrc_with_several_tags_per_line() {
        let lines = parse_lrc("[ar: someone]\n[00:12.50]first\n[01:02.00][00:30.25]again\n[00:40.00]");
        let got: Vec<_> = lines.iter().map(|l| (l.ms, l.text.as_str())).collect();
        assert_eq!(
            got,
            vec![
                (Some(12_500), "first"),
                (Some(30_250), "again"),
                (Some(40_000), ""),
                (Some(62_000), "again")
            ]
        );
    }

    /// Asks LRCLIB itself, so it needs the network: `cargo test -- --ignored`.
    #[test]
    #[ignore]
    fn lrclib_finds_a_known_song() {
        let song: Song = serde_json::from_value(serde_json::json!({
            "id": "test", "title": "Aye", "artist": "Lil Uzi Vert feat. Travis Scott",
            "album": "Pink Tape", "duration": 208,
        }))
        .unwrap();
        let found = from_lrclib(&song).expect("LRCLIB has this song");
        assert_eq!(found.source, "lrclib");
        assert!(found.synced && found.lines.len() > 20, "{} lines", found.lines.len());
    }

    #[test]
    fn finds_the_main_artist_and_bare_title() {
        assert_eq!(main_artist("Lil Uzi Vert feat. Travis Scott"), "Lil Uzi Vert");
        assert_eq!(main_artist("Fred again.. & Skrillex"), "Fred again..");
        assert_eq!(main_artist("Kaikobad"), "Kaikobad");
        assert_eq!(
            bare_title("Jump Out The Coupe (feat. Lil Uzi Vert)"),
            "Jump Out The Coupe"
        );
        assert_eq!(bare_title("Aye"), "Aye");
    }
}
