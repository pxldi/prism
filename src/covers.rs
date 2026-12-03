//! Cover cache on disk. QML loads covers as local files, so no URL with
//! auth parameters ever reaches the UI layer.

use std::fs;
use std::path::PathBuf;

use crate::subsonic::Client;

fn cache_dir() -> PathBuf {
    let dir = dirs::cache_dir().unwrap_or_else(std::env::temp_dir).join("prism/covers");
    let _ = fs::create_dir_all(&dir);
    dir
}

fn file_name(id: &str, size: u32) -> String {
    let safe: String = id
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() || c == '-' { c } else { '_' })
        .collect();
    format!("{safe}-{size}")
}

/// Returns the cached file, fetching it first if needed.
pub fn get(client: &Client, id: &str, size: u32) -> Result<PathBuf, String> {
    let path = cache_dir().join(file_name(id, size));
    if !path.exists() {
        let bytes = client.cover_art(id, size)?;
        let tmp = path.with_extension("part");
        fs::write(&tmp, &bytes).map_err(|e| e.to_string())?;
        fs::rename(&tmp, &path).map_err(|e| e.to_string())?;
    }
    Ok(path)
}

pub fn file_url(path: &std::path::Path) -> String {
    format!("file://{}", path.display())
}
