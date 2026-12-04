//! A KRunner plugin over D-Bus (org.kde.krunner1): typing in KRunner lists
//! songs, albums and artists from the server, and Enter plays one.
//!
//! It lives in the running app, so KRunner only asks while prism is open;
//! data/dev.pxldi.prism.krunner.desktop (installed by tools/install) points
//! KRunner at it. The bus side runs on its own thread with a small Tokio
//! runtime, like MPRIS and the tray.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use zbus::zvariant::Value;

use crate::subsonic::Client;

/// The bus name and path the .desktop file names.
pub const SERVICE: &str = "dev.pxldi.prism.krunner";
const PATH: &str = "/runner";

/// What KRunner asked for: play an item, or put it in the queue.
#[derive(Debug, Clone)]
pub struct Request {
    /// "song", "album" or "artist".
    pub kind: String,
    pub id: String,
    /// "" plays, "next" plays next, "queue" adds to the queue.
    pub action: String,
}

/// The server to search; None while logged out.
type Shared = Arc<Mutex<Option<Arc<Client>>>>;

pub struct Runner {
    client: Shared,
}

impl Runner {
    pub fn spawn(on_run: impl Fn(Request) + Send + Sync + 'static) -> Self {
        let client: Shared = Arc::default();
        let iface = Iface {
            client: client.clone(),
            on_run: Arc::new(on_run),
        };
        std::thread::spawn(move || {
            let rt = match tokio::runtime::Builder::new_current_thread().enable_all().build() {
                Ok(rt) => rt,
                Err(e) => return eprintln!("prism: krunner runtime: {e}"),
            };
            rt.block_on(async move {
                if let Err(e) = serve(iface).await {
                    eprintln!("prism: krunner: {e}");
                }
            });
        });
        Self { client }
    }

    pub fn set_client(&self, client: Option<Arc<Client>>) {
        if let Ok(mut c) = self.client.lock() {
            *c = client;
        }
    }
}

async fn serve(iface: Iface) -> zbus::Result<()> {
    let conn = zbus::connection::Builder::session()?
        .serve_at(PATH, iface)?
        .build()
        .await?;
    // zbus asks to replace an owner by default; a second prism (a test run)
    // must leave the name with the one already running.
    conn.request_name_with_flags(SERVICE, zbus::fdo::RequestNameFlags::DoNotQueue.into())
        .await?;
    // The connection serves as long as it is alive.
    std::future::pending::<()>().await;
    Ok(())
}

struct Iface {
    client: Shared,
    on_run: Arc<dyn Fn(Request) + Send + Sync>,
}

/// One KRunner result: id, text, icon, match type, relevance, properties.
type Match = (String, String, String, i32, f64, HashMap<String, Value<'static>>);

// KRunner's match types.
const EXACT: i32 = 100;
const POSSIBLE: i32 = 30;

#[zbus::interface(name = "org.kde.krunner1")]
impl Iface {
    /// The buttons next to every result.
    #[zbus(name = "Actions")]
    fn actions(&self) -> Vec<(String, String, String)> {
        vec![
            ("next".into(), "Play next".into(), "media-skip-forward".into()),
            ("queue".into(), "Add to queue".into(), "media-playlist-append".into()),
        ]
    }

    #[zbus(name = "Match")]
    async fn find(&self, query: String) -> Vec<Match> {
        let query = query.trim().to_string();
        let Some(client) = self.client.lock().ok().and_then(|c| c.clone()) else {
            return vec![];
        };
        if query.chars().count() < 3 {
            return vec![];
        }
        // The client blocks (reqwest's blocking API), which must not run on
        // the runtime's thread.
        let (tx, rx) = async_channel::bounded(1);
        let q = query.clone();
        std::thread::spawn(move || {
            let _ = tx.send_blocking(client.search(&q));
        });
        match rx.recv().await {
            Ok(Ok(found)) => matches(&query, found),
            _ => vec![],
        }
    }

    #[zbus(name = "Run")]
    fn run(&self, match_id: String, action_id: String) {
        if let Some((kind, id)) = match_id.split_once(':') {
            (self.on_run)(Request {
                kind: kind.to_string(),
                id: id.to_string(),
                action: action_id,
            });
        }
    }
}

/// Results in KRunner's terms: artists, then albums, then songs, each list
/// in the server's order of relevance.
fn matches(query: &str, found: crate::subsonic::Found) -> Vec<Match> {
    let q = query.to_lowercase();
    let mut out: Vec<Match> = Vec::new();
    let mut push = |kind: &str, id: &str, text: &str, sub: String, icon: &str, rank: f64| {
        let exact = text.to_lowercase() == q;
        let mut props = HashMap::new();
        props.insert("subtext".to_string(), Value::from(sub));
        out.push((
            format!("{kind}:{id}"),
            text.to_string(),
            icon.to_string(),
            if exact { EXACT } else { POSSIBLE },
            if exact { 1.0 } else { rank },
            props,
        ));
    };
    for (i, a) in found.artists.iter().take(3).enumerate() {
        push(
            "artist",
            &a.id,
            &a.name,
            "Artist in prism".into(),
            "view-media-artist",
            0.7 - i as f64 * 0.02,
        );
    }
    for (i, a) in found.albums.iter().take(4).enumerate() {
        let sub = match a.year {
            Some(y) => format!("Album by {} ({y})", a.artist),
            None => format!("Album by {}", a.artist),
        };
        push(
            "album",
            &a.id,
            &a.name,
            sub,
            "media-optical-audio",
            0.6 - i as f64 * 0.02,
        );
    }
    for (i, s) in found.songs.iter().take(6).enumerate() {
        let sub = format!("Song by {} on {}", s.artist, s.album);
        push("song", &s.id, &s.title, sub, "audio-x-generic", 0.5 - i as f64 * 0.02);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::subsonic::{Found, FoundAlbum, FoundArtist};

    #[test]
    fn exact_names_rank_first_and_ids_carry_the_kind() {
        let found = Found {
            artists: vec![FoundArtist {
                id: "ar1".into(),
                name: "Burial".into(),
                cover_art: None,
            }],
            albums: vec![FoundAlbum {
                id: "al1".into(),
                name: "Untrue".into(),
                artist: "Burial".into(),
                year: Some(2007),
                cover_art: None,
                release_types: vec![],
            }],
            songs: vec![],
        };
        let m = matches("burial", found);
        assert_eq!(m.len(), 2);
        assert_eq!((m[0].0.as_str(), m[0].3, m[0].4), ("artist:ar1", EXACT, 1.0));
        assert_eq!((m[1].0.as_str(), m[1].3), ("album:al1", POSSIBLE));
        assert_eq!(m[1].5["subtext"], Value::from("Album by Burial (2007)"));
    }
}
