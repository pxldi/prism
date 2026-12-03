//! The one QObject QML talks to. It runs every server call on a worker thread
//! and queues the results back onto the Qt thread.

use std::pin::Pin;
use std::sync::Arc;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QColor, QString};
use serde_json::json;

use crate::{covers, credentials, palette, subsonic::Client};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qcolor.h");
        type QColor = cxx_qt_lib::QColor;
    }

    unsafe extern "C++" {
        include!("prism/window_effects.h");
        #[namespace = "prism"]
        fn enable_blur_behind(enable: bool);
        #[namespace = "prism"]
        fn use_alpha_buffer();
        #[namespace = "prism"]
        fn set_window_shadow(radius: i32, enable: bool);
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, status)]
        #[qproperty(bool, busy)]
        #[qproperty(QString, albums_json)]
        #[qproperty(QString, album_json)]
        #[qproperty(QColor, accent)]
        #[qproperty(QColor, tint)]
        #[qproperty(QString, backdrop_style)]
        #[qproperty(QString, look)]
        #[qproperty(QString, edge)]
        #[qproperty(QString, colors_json)]
        #[qproperty(QString, shot_path)]
        #[qproperty(i32, shot_delay)]
        #[qproperty(i32, shot_scroll)]
        #[qproperty(i32, shot_settle)]
        #[qproperty(i32, shot_scroll_from)]
        #[qproperty(bool, test_scroll)]
        #[qproperty(i32, window_width)]
        #[qproperty(i32, window_height)]
        type Backend = super::BackendRust;

        #[qinvokable]
        fn refresh(self: Pin<&mut Backend>);

        #[qinvokable]
        fn open_album(self: Pin<&mut Backend>, id: &QString);

        #[qinvokable]
        fn enable_window_blur(self: &Backend, enable: bool);

        #[qinvokable]
        fn window_shadow(self: &Backend, radius: i32, enable: bool);
    }

    impl cxx_qt::Threading for Backend {}
    impl cxx_qt::Initialize for Backend {}
}

pub struct BackendRust {
    status: QString,
    busy: bool,
    // The prototype hands lists to QML as JSON; a QAbstractListModel comes
    // once the views need incremental updates.
    albums_json: QString,
    album_json: QString,
    accent: QColor,
    tint: QColor,
    backdrop_style: QString,
    look: QString,
    edge: QString,
    colors_json: QString,
    shot_path: QString,
    shot_delay: i32,
    shot_scroll: i32,
    shot_settle: i32,
    shot_scroll_from: i32,
    test_scroll: bool,
    window_width: i32,
    window_height: i32,
    client: Option<Arc<Client>>,
}

impl Default for BackendRust {
    fn default() -> Self {
        let p = palette::Palette::default();
        Self {
            status: QString::from("Starting"),
            busy: false,
            albums_json: QString::from("[]"),
            album_json: QString::from("null"),
            accent: rgb(p.accent),
            tint: rgb(p.tint),
            backdrop_style: QString::from(
                &std::env::var("PRISM_BACKDROP").unwrap_or_else(|_| "mesh".into()),
            ),
            colors_json: QString::from(&colors_json(&p)),
            look: QString::from(&std::env::var("PRISM_LOOK").unwrap_or_else(|_| "floating".into())),
            edge: QString::from(&std::env::var("PRISM_EDGE").unwrap_or_else(|_| "aurora".into())),
            shot_path: QString::default(),
            shot_delay: 0,
            shot_scroll: 0,
            shot_settle: 400,
            shot_scroll_from: -1,
            test_scroll: std::env::var_os("PRISM_TEST_SCROLL").is_some(),
            window_width: 1440,
            window_height: 900,
            client: None,
        }
    }
}

fn colors_json(p: &palette::Palette) -> String {
    let hex: Vec<String> =
        p.colors.iter().map(|c| format!("#{:02x}{:02x}{:02x}", c[0], c[1], c[2])).collect();
    serde_json::to_string(&hex).unwrap_or_default()
}

fn rgb(c: [u8; 3]) -> QColor {
    QColor::from_rgb(c[0] as i32, c[1] as i32, c[2] as i32)
}

impl cxx_qt::Initialize for qobject::Backend {
    fn initialize(mut self: Pin<&mut Self>) {
        // tools/shot drives these, so screenshots come out at a fixed size.
        if let Ok(path) = std::env::var("PRISM_SHOT") {
            self.as_mut().set_shot_path(QString::from(&path));
            let delay = std::env::var("PRISM_SHOT_DELAY").ok().and_then(|d| d.parse().ok());
            self.as_mut().set_shot_delay(delay.unwrap_or(4000));
            let scroll = std::env::var("PRISM_SHOT_SCROLL").ok().and_then(|d| d.parse().ok());
            self.as_mut().set_shot_scroll(scroll.unwrap_or(0));
            if let Some(from) = std::env::var("PRISM_SHOT_FROM").ok().and_then(|d| d.parse().ok()) {
                self.as_mut().set_shot_scroll_from(from);
            }
            if let Some(settle) = std::env::var("PRISM_SHOT_SETTLE").ok().and_then(|d| d.parse().ok()) {
                self.as_mut().set_shot_settle(settle);
            }
        }
        if let Some((w, h)) = std::env::var("PRISM_SIZE").ok().and_then(|s| {
            let (w, h) = s.split_once('x')?;
            Some((w.parse().ok()?, h.parse().ok()?))
        }) {
            self.as_mut().set_window_width(w);
            self.as_mut().set_window_height(h);
        }
        self.refresh();
    }
}

impl qobject::Backend {
    fn refresh(mut self: Pin<&mut Self>) {
        self.as_mut().set_busy(true);
        self.as_mut().set_status(QString::from("Connecting"));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = load_library();
            qt.queue(move |mut this| match result {
                Ok((client, albums, first)) => {
                    this.as_mut().rust_mut().client = Some(client);
                    this.as_mut().set_albums_json(QString::from(&albums));
                    this.as_mut().set_status(QString::from(""));
                    if let Some(id) = first {
                        this.open_album(&QString::from(&id));
                    } else {
                        this.set_busy(false);
                    }
                }
                Err(e) => {
                    this.as_mut().set_status(QString::from(&e));
                    this.set_busy(false);
                }
            })
            .ok();
        });
    }

    fn open_album(mut self: Pin<&mut Self>, id: &QString) {
        let Some(client) = self.client.clone() else { return };
        self.as_mut().set_busy(true);
        let id = id.to_string();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = load_album(&client, &id);
            qt.queue(move |mut this| {
                match result {
                    Ok((json, pal)) => {
                        this.as_mut().set_accent(rgb(pal.accent));
                        this.as_mut().set_tint(rgb(pal.tint));
                        this.as_mut().set_colors_json(QString::from(&colors_json(&pal)));
                        this.as_mut().set_album_json(QString::from(&json));
                    }
                    Err(e) => this.as_mut().set_status(QString::from(&e)),
                }
                this.set_busy(false);
            })
            .ok();
        });
    }

    fn enable_window_blur(&self, enable: bool) {
        qobject::enable_blur_behind(enable);
    }

    fn window_shadow(&self, radius: i32, enable: bool) {
        qobject::set_window_shadow(radius, enable);
    }
}

type Library = (Arc<Client>, String, Option<String>);

fn load_library() -> Result<Library, String> {
    let creds = credentials::load()?.ok_or("No server login stored. Run `prism login`.")?;
    let client = Arc::new(Client::new(creds));
    let albums = client.album_list("newest", 60)?;

    // Small covers for the sidebar, four at a time.
    let covers: Vec<Option<String>> = std::thread::scope(|s| {
        let chunks: Vec<_> = albums.chunks(albums.len().div_ceil(4).max(1)).collect();
        let handles: Vec<_> = chunks
            .into_iter()
            .map(|chunk| {
                let client = &client;
                s.spawn(move || {
                    chunk
                        .iter()
                        .map(|a| {
                            let id = a.cover_art.as_deref()?;
                            covers::get(client, id, 128).ok().map(|p| covers::file_url(&p))
                        })
                        .collect::<Vec<_>>()
                })
            })
            .collect();
        handles.into_iter().flat_map(|h| h.join().unwrap_or_default()).collect()
    });

    let list: Vec<_> = albums
        .iter()
        .zip(covers)
        .map(|(a, cover)| {
            json!({
                "id": a.id, "name": a.name, "artist": a.artist,
                "year": a.year, "songCount": a.song_count, "cover": cover,
            })
        })
        .collect();
    // tools/shot can open another album than the newest.
    let pick = std::env::var("PRISM_ALBUM").ok().and_then(|n| n.parse::<usize>().ok()).unwrap_or(0);
    let first = albums.get(pick).or(albums.first()).map(|a| a.id.clone());
    Ok((client, serde_json::to_string(&list).unwrap_or_default(), first))
}

fn load_album(client: &Client, id: &str) -> Result<(String, palette::Palette), String> {
    let album = client.album(id)?;
    let (cover, pal) = match album.cover_art.as_deref().map(|c| covers::get(client, c, 1000)) {
        Some(Ok(path)) => {
            let pal = std::fs::read(&path).map(|b| palette::from_image(&b)).unwrap_or_default();
            (Some(covers::file_url(&path)), pal)
        }
        _ => (None, palette::Palette::default()),
    };
    let multi_disc = album.song.iter().filter_map(|s| s.disc_number).max().unwrap_or(1) > 1;
    let tracks: Vec<_> = album
        .song
        .iter()
        .map(|s| {
            json!({
                "id": s.id, "title": s.title, "artist": s.artist,
                "track": s.track, "disc": s.disc_number, "duration": s.duration,
                "format": s.suffix.as_deref().map(str::to_uppercase),
                "bitRate": s.bit_rate, "starred": s.starred.is_some(),
            })
        })
        .collect();
    let json = json!({
        "id": album.id, "name": album.name, "artist": album.artist,
        "year": album.year, "genre": album.genre, "duration": album.duration,
        "cover": cover, "multiDisc": multi_disc, "tracks": tracks,
    });
    Ok((json.to_string(), pal))
}
