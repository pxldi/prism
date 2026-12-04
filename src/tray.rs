//! The tray icon: a StatusNotifierItem on the session bus, which Plasma's
//! system tray shows. Qt's own tray (and KStatusNotifierItem) needs Qt
//! Widgets for its menu; ksni speaks the protocol and its dbusmenu directly.
//!
//! Like MPRIS, it runs on its own thread with a small Tokio runtime. Clicks
//! go out through a callback; what is playing comes in through a channel.

use std::sync::Arc;

use ksni::TrayMethods;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Action {
    /// Left click: show the window, or hide it when it is in front.
    Toggle,
    /// "Show prism" in the menu: always brings the window forward.
    Show,
    PlayPause,
    Next,
    Previous,
    MiniPlayer,
    Quit,
}

impl Action {
    pub fn name(self) -> &'static str {
        match self {
            Action::Toggle => "toggle",
            Action::Show => "show",
            Action::PlayPause => "playPause",
            Action::Next => "next",
            Action::Previous => "previous",
            Action::MiniPlayer => "mini",
            Action::Quit => "quit",
        }
    }
}

#[derive(Debug, Clone)]
enum Update {
    Now {
        title: String,
        artist: String,
        playing: bool,
    },
    Stop,
}

pub struct Tray {
    tx: async_channel::Sender<Update>,
}

impl Tray {
    pub fn spawn(on_action: impl Fn(Action) + Send + Sync + 'static) -> Self {
        let (tx, rx) = async_channel::unbounded::<Update>();
        let icon = Icon {
            title: String::new(),
            artist: String::new(),
            playing: false,
            act: Arc::new(on_action),
            pixmaps: pixmaps(),
        };
        std::thread::spawn(move || {
            let rt = match tokio::runtime::Builder::new_current_thread().enable_all().build() {
                Ok(rt) => rt,
                Err(e) => return eprintln!("prism: tray runtime: {e}"),
            };
            rt.block_on(async move {
                // Tests have no system tray on their private bus; they
                // register the item anyway and call it with busctl.
                let assume = std::env::var_os("PRISM_TRAY_ASSUME").is_some();
                let handle = match icon.assume_sni_available(assume).spawn().await {
                    Ok(h) => h,
                    Err(e) => return eprintln!("prism: tray: {e}"),
                };
                while let Ok(update) = rx.recv().await {
                    match update {
                        Update::Now { title, artist, playing } => {
                            handle
                                .update(|i| {
                                    i.title = title;
                                    i.artist = artist;
                                    i.playing = playing;
                                })
                                .await;
                        }
                        Update::Stop => {
                            handle.shutdown().await;
                            break;
                        }
                    }
                }
            });
        });
        Self { tx }
    }

    /// What is playing, for the tooltip and the menu's play/pause entry.
    pub fn now(&self, title: &str, artist: &str, playing: bool) {
        let _ = self.tx.try_send(Update::Now {
            title: title.to_string(),
            artist: artist.to_string(),
            playing,
        });
    }
}

impl Drop for Tray {
    fn drop(&mut self) {
        let _ = self.tx.try_send(Update::Stop);
    }
}

struct Icon {
    title: String,
    artist: String,
    playing: bool,
    act: Arc<dyn Fn(Action) + Send + Sync>,
    pixmaps: Vec<ksni::Icon>,
}

impl Icon {
    fn item(&self, label: String, icon: &str, action: Action, enabled: bool) -> ksni::MenuItem<Self> {
        ksni::menu::StandardItem {
            label,
            icon_name: icon.into(),
            enabled,
            activate: Box::new(move |this: &mut Self| (this.act)(action)),
            ..Default::default()
        }
        .into()
    }
}

impl ksni::Tray for Icon {
    fn id(&self) -> String {
        "prism".into()
    }

    fn title(&self) -> String {
        "prism".into()
    }

    fn category(&self) -> ksni::Category {
        ksni::Category::ApplicationStatus
    }

    // The pixmaps are drawn into the binary, so the icon also shows when
    // prism runs from the build tree without tools/install.
    fn icon_pixmap(&self) -> Vec<ksni::Icon> {
        self.pixmaps.clone()
    }

    fn tool_tip(&self) -> ksni::ToolTip {
        let description = if self.title.is_empty() {
            String::new()
        } else {
            format!("{}\n{}", self.title, self.artist)
        };
        ksni::ToolTip {
            title: "prism".into(),
            description,
            icon_pixmap: self.pixmaps.clone(),
            ..Default::default()
        }
    }

    fn activate(&mut self, _x: i32, _y: i32) {
        (self.act)(Action::Toggle);
    }

    // Middle click.
    fn secondary_activate(&mut self, _x: i32, _y: i32) {
        (self.act)(Action::PlayPause);
    }

    fn menu(&self) -> Vec<ksni::MenuItem<Self>> {
        let has_track = !self.title.is_empty();
        let (label, icon) = if self.playing {
            ("Pause", "media-playback-pause")
        } else {
            ("Play", "media-playback-start")
        };
        vec![
            self.item(label.into(), icon, Action::PlayPause, has_track),
            self.item("Next".into(), "media-skip-forward", Action::Next, has_track),
            self.item("Previous".into(), "media-skip-backward", Action::Previous, has_track),
            ksni::MenuItem::Separator,
            self.item("Show prism".into(), "window", Action::Show, true),
            self.item("Mini player".into(), "view-restore", Action::MiniPlayer, true),
            ksni::MenuItem::Separator,
            self.item("Quit".into(), "application-exit", Action::Quit, true),
        ]
    }
}

/// The app icon in the sizes a panel asks for, as ARGB32 in network byte
/// order.
fn pixmaps() -> Vec<ksni::Icon> {
    let pngs: [&[u8]; 4] = [
        include_bytes!("../data/icons/hicolor/22x22/apps/dev.pxldi.prism.png"),
        include_bytes!("../data/icons/hicolor/32x32/apps/dev.pxldi.prism.png"),
        include_bytes!("../data/icons/hicolor/48x48/apps/dev.pxldi.prism.png"),
        include_bytes!("../data/icons/hicolor/64x64/apps/dev.pxldi.prism.png"),
    ];
    pngs.iter()
        .filter_map(|png| image::load_from_memory(png).ok())
        .map(|img| {
            let rgba = img.to_rgba8();
            let (width, height) = rgba.dimensions();
            let data = rgba.pixels().flat_map(|p| [p[3], p[0], p[1], p[2]]).collect();
            ksni::Icon {
                width: width as i32,
                height: height as i32,
                data,
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::pixmaps;

    #[test]
    fn icon_pixmaps_are_argb_in_four_sizes() {
        let icons = pixmaps();
        assert_eq!(icons.iter().map(|i| i.width).collect::<Vec<_>>(), [22, 32, 48, 64]);
        for i in &icons {
            assert_eq!(i.data.len(), (i.width * i.height * 4) as usize);
        }
    }
}
