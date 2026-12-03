//! MPRIS on the session bus, so media keys, the Plasma media widget and KDE
//! Connect can see and control prism.
//!
//! mpris-server's `Player` is single-threaded and async, so it lives on its
//! own thread with a small Tokio runtime. Commands from the bus go out through
//! a callback; state from the player comes in through a channel.

use std::sync::Arc;

use mpris_server::{Metadata, PlaybackStatus, Player, Time, TrackId};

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
}

#[derive(Debug, Clone)]
pub enum Update {
    Status { playing: bool, has_track: bool },
    Track { index: usize, title: String, artist: String, album: String, art: Option<String>, seconds: f64 },
    NoTrack,
    Position(f64),
    Seeked(f64),
    Volume(f64),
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

    tokio::task::spawn_local(player.run());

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
            Update::Track { index, title, artist, album, art, seconds } => {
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
        };
        if let Err(e) = result {
            eprintln!("prism: mpris update: {e}");
        }
    }
    Ok(())
}

fn track_id(index: usize) -> TrackId {
    TrackId::try_from(format!("/dev/pxldi/prism/track/{index}")).unwrap_or(TrackId::NO_TRACK)
}
