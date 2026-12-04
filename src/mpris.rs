//! MPRIS on the session bus, so media keys, the Plasma media widget and KDE
//! Connect can see and control prism.
//!
//! mpris-server's `Player` is single-threaded and async, so it lives on its
//! own thread with a small Tokio runtime. Commands from the bus go out through
//! a callback; state from the player comes in through a channel.
//!
//! The same thread sends the desktop notification for a new song, as it
//! already has a runtime and the bus.

use std::collections::HashMap;
use std::sync::Arc;

use mpris_server::zbus::{self, Variant};

use mpris_server::{LoopStatus, Metadata, PlaybackStatus, Player, Time, TrackId};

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
    /// A desktop notification for the song that just started; `image` is a
    /// cover file on disk.
    Notify {
        title: String,
        artist: String,
        album: String,
        image: Option<String>,
    },
}

pub struct Mpris {
    tx: async_channel::Sender<Update>,
}

impl Mpris {
    pub fn spawn(on_command: impl Fn(Command) + Send + Sync + 'static) -> Self {
        let (tx, rx) = async_channel::unbounded::<Update>();
        let on_command = Arc::new(on_command);
        // Tests put MPRIS on a private bus so it does not show up in the
        // desktop's media widget. Only then, and only after the keyring was
        // read, is the process-wide bus address changed.
        if let Ok(bus) = std::env::var("PRISM_MPRIS_BUS") {
            // SAFETY: test-only; no other thread reads the variable now.
            unsafe { std::env::set_var("DBUS_SESSION_BUS_ADDRESS", bus) };
        }
        std::thread::spawn(move || {
            let rt = match tokio::runtime::Builder::new_current_thread().enable_all().build() {
                Ok(rt) => rt,
                Err(e) => return eprintln!("prism: mpris runtime: {e}"),
            };
            let local = tokio::task::LocalSet::new();
            local.block_on(&rt, async move {
                if let Err(e) = serve(rx, on_command).await {
                    eprintln!("prism: mpris: {e}");
                }
            });
        });
        Self { tx }
    }

    pub fn send(&self, update: Update) {
        let _ = self.tx.try_send(update);
    }
}

async fn serve(
    rx: async_channel::Receiver<Update>,
    cmd: Arc<dyn Fn(Command) + Send + Sync>,
) -> mpris_server::zbus::Result<()> {
    let player = Player::builder("prism")
        .identity("prism")
        .desktop_entry("dev.pxldi.prism")
        .can_play(true)
        .can_pause(true)
        .can_seek(true)
        .can_go_next(true)
        .can_go_previous(true)
        .can_control(true)
        .build()
        .await?;

    let c = cmd.clone();
    player.connect_play_pause(move |_| c(Command::PlayPause));
    let c = cmd.clone();
    player.connect_play(move |_| c(Command::Play));
    let c = cmd.clone();
    player.connect_pause(move |_| c(Command::Pause));
    let c = cmd.clone();
    player.connect_stop(move |_| c(Command::Stop));
    let c = cmd.clone();
    player.connect_next(move |_| c(Command::Next));
    let c = cmd.clone();
    player.connect_previous(move |_| c(Command::Previous));
    let c = cmd.clone();
    player.connect_seek(move |_, offset| c(Command::SeekBy(offset.as_micros() as f64 / 1e6)));
    let c = cmd.clone();
    player.connect_set_position(move |_, _, at| c(Command::SeekTo(at.as_micros() as f64 / 1e6)));
    let c = cmd.clone();
    player.connect_set_volume(move |_, v| c(Command::Volume(v)));
    let c = cmd.clone();
    player.connect_set_shuffle(move |_, on| c(Command::Shuffle(on)));
    let c = cmd.clone();
    player.connect_set_loop_status(move |_, status| {
        c(Command::Repeat(match status {
            LoopStatus::None => "off",
            LoopStatus::Playlist => "all",
            LoopStatus::Track => "one",
        }))
    });

    tokio::task::spawn_local(player.run());

    let mut notes = Notes::default();
    while let Ok(update) = rx.recv().await {
        let result = match update {
            Update::Status { playing, has_track } => {
                let status = match (has_track, playing) {
                    (false, _) => PlaybackStatus::Stopped,
                    (true, true) => PlaybackStatus::Playing,
                    (true, false) => PlaybackStatus::Paused,
                };
                player.set_playback_status(status).await
            }
            Update::Track {
                index,
                title,
                artist,
                album,
                art,
                seconds,
            } => {
                let mut meta = Metadata::builder()
                    .trackid(track_id(index))
                    .title(title)
                    .artist([artist])
                    .album(album)
                    .length(Time::from_micros((seconds * 1e6) as i64));
                if let Some(art) = art {
                    meta = meta.art_url(art);
                }
                player.set_position(Time::ZERO);
                player.set_metadata(meta.build()).await
            }
            Update::NoTrack => player.set_metadata(Metadata::new()).await,
            // Position is polled by clients, so it is set without a signal.
            Update::Position(s) => {
                player.set_position(Time::from_micros((s * 1e6) as i64));
                Ok(())
            }
            Update::Seeked(s) => {
                let t = Time::from_micros((s * 1e6) as i64);
                player.set_position(t);
                player.seeked(t).await
            }
            Update::Volume(v) => player.set_volume(v).await,
            Update::Shuffle(on) => player.set_shuffle(on).await,
            Update::Repeat(mode) => {
                let status = match mode.as_str() {
                    "all" => LoopStatus::Playlist,
                    "one" => LoopStatus::Track,
                    _ => LoopStatus::None,
                };
                player.set_loop_status(status).await
            }
            Update::Notify {
                title,
                artist,
                album,
                image,
            } => {
                let body = match (artist.is_empty(), album.is_empty()) {
                    (false, false) => format!("{artist} • {album}"),
                    (false, true) => artist,
                    _ => album,
                };
                notes.show(&title, &body, image.as_deref()).await
            }
        };
        if let Err(e) = result {
            eprintln!("prism: mpris update: {e}");
        }
    }
    Ok(())
}

/// org.freedesktop.Notifications, connected on first use. Each new song
/// replaces the last one's notification instead of stacking up.
#[derive(Default)]
struct Notes {
    bus: Option<zbus::Connection>,
    last: u32,
}

impl Notes {
    async fn show(&mut self, title: &str, body: &str, image: Option<&str>) -> zbus::Result<()> {
        if self.bus.is_none() {
            self.bus = Some(zbus::Connection::session().await?);
        }
        let Some(bus) = self.bus.as_ref() else {
            return Ok(());
        };
        let mut hints: HashMap<&str, Variant> = HashMap::new();
        hints.insert("desktop-entry", Variant::from("dev.pxldi.prism"));
        // Song changes are not worth keeping in the notification history.
        hints.insert("transient", Variant::from(true));
        if let Some(image) = image {
            hints.insert("image-path", Variant::from(image));
        }
        let reply = bus
            .call_method(
                Some("org.freedesktop.Notifications"),
                "/org/freedesktop/Notifications",
                Some("org.freedesktop.Notifications"),
                "Notify",
                &(
                    "prism",
                    self.last,
                    "dev.pxldi.prism",
                    title,
                    body,
                    Vec::<&str>::new(),
                    hints,
                    5000i32,
                ),
            )
            .await?;
        self.last = reply.body().deserialize::<u32>()?;
        Ok(())
    }
}

fn track_id(index: usize) -> TrackId {
    TrackId::try_from(format!("/dev/pxldi/prism/track/{index}")).unwrap_or(TrackId::NO_TRACK)
}
