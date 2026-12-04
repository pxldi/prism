//! Read-only Subsonic client (blocking; callers run it off the GUI thread).

use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Duration;

use serde::Deserialize;
use serde_json::Value;

use crate::credentials::Credentials;

const API_VERSION: &str = "1.16.1";
const CLIENT: &str = "prism";

pub struct Client {
    creds: Credentials,
    http: reqwest::blocking::Client,
    /// Aurral rejects token auth until the account has logged in with a
    /// password once, so after the first such refusal we send `p=enc:`.
    plain_password: AtomicBool,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct AlbumSummary {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub artist: String,
    pub cover_art: Option<String>,
    pub year: Option<i32>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Genre {
    pub value: String,
    #[serde(default)]
    pub album_count: u32,
    #[serde(default)]
    pub song_count: u32,
}

/// A starred album in the library; `release_types` says album, EP, single.
#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StarredAlbum {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub artist: String,
    pub cover_art: Option<String>,
    pub starred: Option<String>,
    #[serde(default)]
    pub release_types: Vec<String>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StarredArtist {
    pub id: String,
    pub name: String,
    pub cover_art: Option<String>,
    pub starred: Option<String>,
}

/// An album in an artist's discography.
#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ArtistAlbum {
    pub id: String,
    pub name: String,
    pub year: Option<i32>,
    pub cover_art: Option<String>,
    #[serde(default)]
    pub release_types: Vec<String>,
}

/// An album in search results.
#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FoundAlbum {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub artist: String,
    pub year: Option<i32>,
    pub cover_art: Option<String>,
    #[serde(default)]
    pub release_types: Vec<String>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FoundArtist {
    pub id: String,
    pub name: String,
    pub cover_art: Option<String>,
}

#[derive(Debug, Default)]
pub struct Found {
    pub artists: Vec<FoundArtist>,
    pub albums: Vec<FoundAlbum>,
    pub songs: Vec<Song>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Artist {
    pub id: String,
    pub name: String,
    pub cover_art: Option<String>,
    pub starred: Option<String>,
    #[serde(default)]
    pub album: Vec<ArtistAlbum>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Playlist {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub owner: String,
    pub created: Option<String>,
    pub changed: Option<String>,
    pub cover_art: Option<String>,
    /// Songs; only filled by `getPlaylist`.
    #[serde(default)]
    pub entry: Vec<Song>,
}

/// The queue saved with `savePlayQueue`; `position` is in milliseconds.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlayQueue {
    pub current: Option<String>,
    #[serde(default)]
    pub position: u64,
    #[serde(default)]
    pub entry: Vec<Song>,
}

#[derive(Debug, Default)]
pub struct Starred {
    pub songs: Vec<Song>,
    pub albums: Vec<StarredAlbum>,
    pub artists: Vec<StarredArtist>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Song {
    pub id: String,
    pub title: String,
    #[serde(default)]
    pub artist: String,
    #[serde(default)]
    pub album: String,
    pub album_id: Option<String>,
    pub artist_id: Option<String>,
    pub cover_art: Option<String>,
    pub track: Option<i32>,
    pub disc_number: Option<i32>,
    #[serde(default)]
    pub duration: i32,
    pub suffix: Option<String>,
    pub bit_rate: Option<i32>,
    pub starred: Option<String>,
}

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Album {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub artist: String,
    pub artist_id: Option<String>,
    pub starred: Option<String>,
    pub cover_art: Option<String>,
    pub year: Option<i32>,
    pub genre: Option<String>,
    #[serde(default)]
    pub duration: i32,
    #[serde(default)]
    pub song: Vec<Song>,
}

impl Client {
    pub fn new(creds: Credentials) -> Self {
        let http = reqwest::blocking::Client::builder()
            .timeout(Duration::from_secs(20))
            .user_agent(concat!("prism/", env!("CARGO_PKG_VERSION")))
            .build()
            .expect("HTTP client");
        Self {
            creds,
            http,
            plain_password: AtomicBool::new(false),
        }
    }

    fn auth_params(&self) -> Vec<(&'static str, String)> {
        let mut params = vec![
            ("u", self.creds.username.clone()),
            ("v", API_VERSION.to_string()),
            ("c", CLIENT.to_string()),
            ("f", "json".to_string()),
        ];
        if self.plain_password.load(Ordering::Relaxed) {
            let hex: String = self.creds.password.bytes().map(|b| format!("{b:02x}")).collect();
            params.push(("p", format!("enc:{hex}")));
        } else {
            let mut salt = [0u8; 8];
            getrandom::fill(&mut salt).expect("random salt");
            let salt: String = salt.iter().map(|b| format!("{b:02x}")).collect();
            let token = md5::compute(format!("{}{}", self.creds.password, salt));
            params.push(("t", format!("{token:x}")));
            params.push(("s", salt));
        }
        params
    }

    fn endpoint(&self, method: &str) -> String {
        format!("{}/rest/{method}", self.creds.url.trim_end_matches('/'))
    }

    fn call(&self, method: &str, extra: &[(&str, &str)]) -> Result<Value, String> {
        match self.call_once(method, extra) {
            // 40 wrong credentials, 41 token auth not supported. Aurral answers
            // 40 to a token it cannot check, so retry once with the password.
            Err(ApiError::Subsonic(code, _))
                if (code == 40 || code == 41) && !self.plain_password.load(Ordering::Relaxed) =>
            {
                self.plain_password.store(true, Ordering::Relaxed);
                self.call_once(method, extra).map_err(|e| e.to_string())
            }
            other => other.map_err(|e| e.to_string()),
        }
    }

    fn call_once(&self, method: &str, extra: &[(&str, &str)]) -> Result<Value, ApiError> {
        let resp = self
            .http
            .get(self.endpoint(method))
            .query(&self.auth_params())
            .query(extra)
            .send()
            .map_err(|e| ApiError::Http(without_query(e)))?;
        let status = resp.status();
        let mut body: Value = resp
            .json()
            .map_err(|e| ApiError::Http(format!("{method}: HTTP {status}, {}", without_query(e))))?;
        let inner = body
            .get_mut("subsonic-response")
            .map(Value::take)
            .ok_or_else(|| ApiError::Http(format!("{method}: no subsonic-response")))?;
        if inner.get("status").and_then(Value::as_str) != Some("ok") {
            let code = inner.pointer("/error/code").and_then(Value::as_i64).unwrap_or(0);
            let msg = inner
                .pointer("/error/message")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            return Err(ApiError::Subsonic(code, msg));
        }
        Ok(inner)
    }

    /// Raw response of any read-only method, for `prism api`.
    pub fn raw(&self, method: &str, params: &[(&str, &str)]) -> Result<Value, String> {
        self.call(method, params)
    }

    pub fn ping(&self) -> Result<(), String> {
        self.call("ping", &[]).map(|_| ())
    }

    pub fn album_list(&self, kind: &str, size: u32) -> Result<Vec<AlbumSummary>, String> {
        let size = size.to_string();
        let v = self.call("getAlbumList2", &[("type", kind), ("size", &size)])?;
        let list = v.pointer("/albumList2/album").cloned().unwrap_or(Value::Array(vec![]));
        serde_json::from_value(list).map_err(|e| format!("getAlbumList2: {e}"))
    }

    /// Albums tagged with a genre, in the server's order.
    pub fn albums_by_genre(&self, genre: &str, size: u32) -> Result<Vec<AlbumSummary>, String> {
        let size = size.to_string();
        let v = self.call(
            "getAlbumList2",
            &[("type", "byGenre"), ("genre", genre), ("size", &size)],
        )?;
        let list = v.pointer("/albumList2/album").cloned().unwrap_or(Value::Array(vec![]));
        serde_json::from_value(list).map_err(|e| format!("getAlbumList2: {e}"))
    }

    pub fn genres(&self) -> Result<Vec<Genre>, String> {
        let v = self.call("getGenres", &[])?;
        let list = v.pointer("/genres/genre").cloned().unwrap_or(Value::Array(vec![]));
        serde_json::from_value(list).map_err(|e| format!("getGenres: {e}"))
    }

    pub fn album(&self, id: &str) -> Result<Album, String> {
        let v = self.call("getAlbum", &[("id", id)])?;
        let album = v.get("album").cloned().ok_or("getAlbum: no album")?;
        serde_json::from_value(album).map_err(|e| format!("getAlbum: {e}"))
    }

    /// Starred songs, albums and artists. Every one carries its `starred`
    /// timestamp, which is what "sort by date liked" uses.
    pub fn starred(&self) -> Result<Starred, String> {
        let v = self.call("getStarred2", &[])?;
        let list = |key: &str| {
            v.pointer(&format!("/starred2/{key}"))
                .cloned()
                .unwrap_or(Value::Array(vec![]))
        };
        Ok(Starred {
            songs: serde_json::from_value(list("song")).map_err(|e| format!("getStarred2 songs: {e}"))?,
            albums: serde_json::from_value(list("album")).map_err(|e| format!("getStarred2 albums: {e}"))?,
            artists: serde_json::from_value(list("artist")).map_err(|e| format!("getStarred2 artists: {e}"))?,
        })
    }

    pub fn starred_songs(&self) -> Result<Vec<Song>, String> {
        Ok(self.starred()?.songs)
    }

    pub fn artist(&self, id: &str) -> Result<Artist, String> {
        let v = self.call("getArtist", &[("id", id)])?;
        let a = v.get("artist").cloned().ok_or("getArtist: no artist")?;
        serde_json::from_value(a).map_err(|e| format!("getArtist: {e}"))
    }

    /// The artist's most played songs (Last.fm on most servers).
    pub fn top_songs(&self, artist: &str, count: u32) -> Result<Vec<Song>, String> {
        let count = count.to_string();
        let v = self.call("getTopSongs", &[("artist", artist), ("count", &count)])?;
        let list = v.pointer("/topSongs/song").cloned().unwrap_or(Value::Array(vec![]));
        serde_json::from_value(list).map_err(|e| format!("getTopSongs: {e}"))
    }

    /// Biography as plain text, if the server has one.
    pub fn artist_bio(&self, id: &str) -> Option<String> {
        let v = self.call("getArtistInfo2", &[("id", id)]).ok()?;
        let html = v.pointer("/artistInfo2/biography")?.as_str()?.to_string();
        // Last.fm biographies end in an HTML link; keep the text only.
        let mut text = String::new();
        let mut in_tag = false;
        for c in html.chars() {
            match c {
                '<' => in_tag = true,
                '>' => in_tag = false,
                _ if !in_tag => text.push(c),
                _ => {}
            }
        }
        let text = text.replace("&amp;", "&").replace("&quot;", "\"").replace("&#39;", "'");
        let text = text.trim().trim_end_matches("Read more on Last.fm").trim().to_string();
        (!text.is_empty()).then_some(text)
    }

    pub fn search(&self, query: &str) -> Result<Found, String> {
        let v = self.call(
            "search3",
            &[
                ("query", query),
                ("artistCount", "10"),
                ("albumCount", "12"),
                ("songCount", "20"),
            ],
        )?;
        let list = |key: &str| {
            v.pointer(&format!("/searchResult3/{key}"))
                .cloned()
                .unwrap_or(Value::Array(vec![]))
        };
        Ok(Found {
            artists: serde_json::from_value(list("artist")).map_err(|e| format!("search3 artists: {e}"))?,
            albums: serde_json::from_value(list("album")).map_err(|e| format!("search3 albums: {e}"))?,
            songs: serde_json::from_value(list("song")).map_err(|e| format!("search3 songs: {e}"))?,
        })
    }

    pub fn playlists(&self) -> Result<Vec<Playlist>, String> {
        let v = self.call("getPlaylists", &[])?;
        let list = v
            .pointer("/playlists/playlist")
            .cloned()
            .unwrap_or(Value::Array(vec![]));
        serde_json::from_value(list).map_err(|e| format!("getPlaylists: {e}"))
    }

    pub fn playlist(&self, id: &str) -> Result<Playlist, String> {
        let v = self.call("getPlaylist", &[("id", id)])?;
        let p = v.get("playlist").cloned().ok_or("getPlaylist: no playlist")?;
        serde_json::from_value(p).map_err(|e| format!("getPlaylist: {e}"))
    }

    /// The queue last saved for this account, from any client; `None` if
    /// there is none.
    pub fn play_queue(&self) -> Result<Option<PlayQueue>, String> {
        let v = self.call("getPlayQueue", &[])?;
        match v.get("playQueue") {
            None => Ok(None),
            Some(q) => serde_json::from_value(q.clone())
                .map(Some)
                .map_err(|e| format!("getPlayQueue: {e}")),
        }
    }

    /// Likes or unlikes a song.
    pub fn set_starred(&self, id: &str, starred: bool) -> Result<(), String> {
        self.set_starred_kind("song", id, starred)
    }

    /// Likes or unlikes a song, an album or an artist; each has its own
    /// parameter in the star call.
    pub fn set_starred_kind(&self, kind: &str, id: &str, starred: bool) -> Result<(), String> {
        let key = match kind {
            "album" => "albumId",
            "artist" => "artistId",
            _ => "id",
        };
        self.call(if starred { "star" } else { "unstar" }, &[(key, id)])
            .map(|_| ())
    }

    pub fn song(&self, id: &str) -> Result<Song, String> {
        let v = self.call("getSong", &[("id", id)])?;
        let song = v.get("song").cloned().ok_or("getSong: no song")?;
        serde_json::from_value(song).map_err(|e| format!("getSong: {e}"))
    }

    pub fn server_url(&self) -> &str {
        &self.creds.url
    }

    pub fn username(&self) -> &str {
        &self.creds.username
    }

    /// Creates a playlist with these songs and returns its id. Servers
    /// before OpenSubsonic answer without the playlist; then it is `None`.
    pub fn create_playlist(&self, name: &str, song_ids: &[String]) -> Result<Option<String>, String> {
        let mut params: Vec<(&str, &str)> = vec![("name", name)];
        params.extend(song_ids.iter().map(|id| ("songId", id.as_str())));
        let v = self.call("createPlaylist", &params)?;
        Ok(v.pointer("/playlist/id").and_then(Value::as_str).map(str::to_string))
    }

    pub fn rename_playlist(&self, id: &str, name: &str) -> Result<(), String> {
        self.call("updatePlaylist", &[("playlistId", id), ("name", name)])
            .map(|_| ())
    }

    pub fn delete_playlist(&self, id: &str) -> Result<(), String> {
        self.call("deletePlaylist", &[("id", id)]).map(|_| ())
    }

    /// Removes the song at `index` (0-based, in the playlist's order).
    pub fn remove_from_playlist(&self, id: &str, index: usize) -> Result<(), String> {
        let index = index.to_string();
        self.call("updatePlaylist", &[("playlistId", id), ("songIndexToRemove", &index)])
            .map(|_| ())
    }

    /// Songs like this one (OpenSubsonic/Subsonic getSimilarSongs).
    pub fn similar_songs(&self, id: &str, count: u32) -> Result<Vec<Song>, String> {
        self.song_list(
            "getSimilarSongs",
            "/similarSongs/song",
            &[("id", id), ("count", &count.to_string())],
        )
    }

    /// Songs like this artist's (getSimilarSongs2).
    pub fn similar_songs2(&self, artist_id: &str, count: u32) -> Result<Vec<Song>, String> {
        self.song_list(
            "getSimilarSongs2",
            "/similarSongs2/song",
            &[("id", artist_id), ("count", &count.to_string())],
        )
    }

    pub fn random_songs(&self, size: u32) -> Result<Vec<Song>, String> {
        self.song_list("getRandomSongs", "/randomSongs/song", &[("size", &size.to_string())])
    }

    /// A random pick of a genre's songs: the genre mix.
    pub fn random_songs_in(&self, genre: &str, size: u32) -> Result<Vec<Song>, String> {
        self.song_list(
            "getRandomSongs",
            "/randomSongs/song",
            &[("size", &size.to_string()), ("genre", genre)],
        )
    }

    fn song_list(&self, method: &str, pointer: &str, params: &[(&str, &str)]) -> Result<Vec<Song>, String> {
        let v = self.call(method, params)?;
        let list = v.pointer(pointer).cloned().unwrap_or(Value::Array(vec![]));
        serde_json::from_value(list).map_err(|e| format!("{method}: {e}"))
    }

    /// Appends songs to the end of a playlist.
    pub fn add_to_playlist(&self, playlist_id: &str, song_ids: &[String]) -> Result<(), String> {
        let mut params: Vec<(&str, &str)> = vec![("playlistId", playlist_id)];
        params.extend(song_ids.iter().map(|id| ("songIdToAdd", id.as_str())));
        self.call("updatePlaylist", &params).map(|_| ())
    }

    /// URL mpv streams a song from. It carries the auth parameters, so it
    /// goes to mpv only, never to QML or a log. `format=raw` asks for the
    /// original file instead of a transcode.
    pub fn stream_url(&self, id: &str) -> String {
        let mut url = reqwest::Url::parse(&self.endpoint("stream")).expect("server URL");
        {
            let mut q = url.query_pairs_mut();
            for (k, v) in self.auth_params() {
                q.append_pair(k, &v);
            }
            q.append_pair("id", id);
            q.append_pair("format", "raw");
        }
        url.to_string()
    }

    /// Saves the queue, the current song and the position in it. The Discord
    /// presence service polls `getPlayQueue` to notice pauses.
    pub fn save_play_queue(&self, ids: &[String], current: &str, position_ms: u64) -> Result<(), String> {
        let position = position_ms.to_string();
        let mut params: Vec<(&str, &str)> = ids.iter().map(|id| ("id", id.as_str())).collect();
        params.push(("current", current));
        params.push(("position", &position));
        self.call("savePlayQueue", &params).map(|_| ())
    }

    /// `submission = false` reports now playing; `true` records a play,
    /// which is the only way Aurral counts one.
    pub fn scrobble(&self, id: &str, started_ms: u64, submission: bool) -> Result<(), String> {
        let time = started_ms.to_string();
        let submission = if submission { "true" } else { "false" };
        self.call("scrobble", &[("id", id), ("time", &time), ("submission", submission)])
            .map(|_| ())
    }

    pub fn cover_art(&self, id: &str, size: u32) -> Result<Vec<u8>, String> {
        let size = size.to_string();
        let resp = self
            .http
            .get(self.endpoint("getCoverArt"))
            .query(&self.auth_params())
            .query(&[("id", id), ("size", size.as_str())])
            .send()
            .map_err(without_query)?;
        let is_image = resp
            .headers()
            .get(reqwest::header::CONTENT_TYPE)
            .and_then(|v| v.to_str().ok())
            .is_some_and(|ct| ct.starts_with("image/"));
        if !resp.status().is_success() || !is_image {
            return Err(format!("getCoverArt {id}: HTTP {}", resp.status()));
        }
        resp.bytes().map(|b| b.to_vec()).map_err(without_query)
    }
}

enum ApiError {
    Http(String),
    Subsonic(i64, String),
}

impl std::fmt::Display for ApiError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            ApiError::Http(m) => f.write_str(m),
            ApiError::Subsonic(code, m) => write!(f, "server error {code}: {m}"),
        }
    }
}

/// reqwest errors print the full URL, and ours carries the token or password.
fn without_query(e: reqwest::Error) -> String {
    e.without_url().to_string()
}
