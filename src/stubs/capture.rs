//! Stands in for the PipeWire capture: the visualizer gets no frames and
//! mpv plays straight to the chosen output, with no delay loopback.

use crate::spectrum::Frame;

/// Never offered by mpv here; kept so the bridge can filter it out as on
/// Linux.
pub const SYNC_DEVICE: &str = "pipewire/prism.sync";

pub struct Capture;

impl Capture {
    pub fn spawn(_emit: impl Fn(Frame) + Send + 'static) -> Self {
        Self
    }

    pub fn set_active(&self, _active: bool) {}

    /// No loopback to put in front of the output, so mpv never plays to
    /// SYNC_DEVICE.
    pub fn route(&self, _target: Option<String>) -> bool {
        false
    }
}
