//! Server login, kept in the Secret Service keyring (KWallet on Plasma), or
//! in the Credential Manager on Windows.

use std::sync::Once;

use keyring_core::Entry;
use serde::{Deserialize, Serialize};

const SERVICE: &str = "prism";
const ACCOUNT: &str = "subsonic-server";

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Credentials {
    pub url: String,
    pub username: String,
    pub password: String,
}

/// PRISM_ACCOUNT keeps a second login under its own keyring entry, such as
/// a sample account for screenshots, next to the everyday one.
fn account() -> String {
    match std::env::var("PRISM_ACCOUNT") {
        Ok(name) if !name.trim().is_empty() => format!("{ACCOUNT}-{}", name.trim()),
        _ => ACCOUNT.to_string(),
    }
}

fn entry() -> Result<Entry, String> {
    static INIT: Once = Once::new();
    let mut err = None;
    #[cfg(target_os = "linux")]
    INIT.call_once(|| match zbus_secret_service_keyring_store::Store::new() {
        Ok(store) => keyring_core::set_default_store(store),
        Err(e) => err = Some(format!("Secret Service not reachable: {e}")),
    });
    // Windows keeps it in the Credential Manager.
    #[cfg(windows)]
    INIT.call_once(|| match windows_native_keyring_store::Store::new() {
        Ok(store) => keyring_core::set_default_store(store),
        Err(e) => err = Some(format!("Credential Manager not reachable: {e}")),
    });
    if let Some(e) = err {
        return Err(e);
    }
    Entry::new(SERVICE, &account()).map_err(|e| e.to_string())
}

/// The whole login is one JSON secret, so URL and username never land in a
/// config file either.
pub fn load() -> Result<Option<Credentials>, String> {
    match entry()?.get_password() {
        Ok(json) => serde_json::from_str(&json)
            .map(Some)
            .map_err(|e| format!("keyring entry is not valid: {e}")),
        Err(keyring_core::Error::NoEntry) => Ok(None),
        Err(e) => Err(e.to_string()),
    }
}

/// Logs out: the stored login is gone from the keyring.
pub fn delete() -> Result<(), String> {
    match entry()?.delete_credential() {
        Ok(()) | Err(keyring_core::Error::NoEntry) => Ok(()),
        Err(e) => Err(e.to_string()),
    }
}

pub fn store(creds: &Credentials) -> Result<(), String> {
    let json = serde_json::to_string(creds).map_err(|e| e.to_string())?;
    entry()?.set_password(&json).map_err(|e| e.to_string())
}
