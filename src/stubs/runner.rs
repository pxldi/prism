//! Stands in for the KRunner plugin, which only exists on Plasma.

// Nothing asks without KRunner, so no request is ever built.
#![allow(dead_code)]

use std::sync::Arc;

use crate::subsonic::Client;

#[derive(Debug, Clone)]
pub struct Request {
    /// "song", "album" or "artist".
    pub kind: String,
    pub id: String,
    /// "" plays, "next" plays next, "queue" adds to the queue.
    pub action: String,
}

pub struct Runner;

impl Runner {
    pub fn spawn(_on_run: impl Fn(Request) + Send + Sync + 'static) -> Self {
        Self
    }

    pub fn set_client(&self, _client: Option<Arc<Client>>) {}
}
