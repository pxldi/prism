//! Stands in for the StatusNotifierItem tray where there is no D-Bus
//! session bus: the setting exists, but no icon shows up yet.

// Nothing clicks a missing icon, so most actions are never built.
#![allow(dead_code)]

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Action {
    Toggle,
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

pub struct Tray;

impl Tray {
    pub fn spawn(_on_action: impl Fn(Action) + Send + Sync + 'static) -> Self {
        Self
    }

    pub fn now(&self, _title: &str, _artist: &str, _playing: bool) {}
}
