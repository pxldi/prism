//! Cover cache on disk. QML loads covers as local files, so no URL with
//! auth parameters ever reaches the UI layer.

use std::fs;
use std::path::PathBuf;

use crate::subsonic::Client;

fn cache_dir() -> PathBuf {
    let dir = dirs::cache_dir()
        .unwrap_or_else(std::env::temp_dir)
        .join("prism/covers");
    let _ = fs::create_dir_all(&dir);
    dir
}

fn safe_name(id: &str) -> String {
    id.chars()
        .map(|c| if c.is_ascii_alphanumeric() || c == '-' { c } else { '_' })
        .collect()
}

fn file_name(id: &str, size: u32) -> String {
    format!("{}-{size}", safe_name(id))
}

/// A playlist's cover keeps its id when the server redraws it from new
/// songs. With the playlist's last change as `stamp`, this drops every
/// cached size of the cover when the stamp moved since it was cached.
/// Returns whether files were dropped.
pub fn forget_if_changed(id: &str, stamp: &str) -> bool {
    let dir = cache_dir();
    let safe = safe_name(id);
    let marker = dir.join(format!("{safe}.stamp"));
    if fs::read_to_string(&marker).ok().as_deref() == Some(stamp) {
        return false;
    }
    let mut dropped = false;
    if let Ok(entries) = fs::read_dir(&dir) {
        for entry in entries.flatten() {
            let name = entry.file_name();
            if name.to_str().is_some_and(|n| is_cached_size_of(n, &safe)) {
                dropped |= fs::remove_file(entry.path()).is_ok();
            }
        }
    }
    let _ = fs::write(&marker, stamp);
    dropped
}

/// "<safe>-<size>" or "<safe>-<size>-r<thumb>-<radius>.png", and not the
/// files of an id that merely starts the same ("pl-1" against "pl-1-2").
fn is_cached_size_of(name: &str, safe: &str) -> bool {
    let Some(rest) = name.strip_prefix(safe).and_then(|r| r.strip_prefix('-')) else {
        return false;
    };
    let after = rest.trim_start_matches(|c: char| c.is_ascii_digit());
    after.len() < rest.len() && (after.is_empty() || after.starts_with("-r"))
}

/// A file URL that changes when the file does, so QML's image cache, keyed
/// by URL, does not keep showing a replaced cover.
pub fn versioned_url(path: &std::path::Path) -> String {
    let stamp = fs::metadata(path)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map(|d| d.as_millis())
        .unwrap_or(0);
    format!("{}?v={stamp}", file_url(path))
}

/// Where a cover of `size` px is cached, whether it is there yet or not.
pub fn path(id: &str, size: u32) -> PathBuf {
    cache_dir().join(file_name(id, size))
}

/// Where its rounded thumbnail goes (see `rounded_thumb`).
pub fn thumb_path(id: &str, size: u32, thumb: u32, radius: f32) -> PathBuf {
    thumb_name(&path(id, size), thumb, radius)
}

fn thumb_name(cover: &std::path::Path, size: u32, radius: f32) -> PathBuf {
    cover.with_file_name(format!(
        "{}-r{size}-{}.png",
        cover.file_name().and_then(|n| n.to_str()).unwrap_or("cover"),
        radius.round() as u32
    ))
}

/// Fetches the cover if needed and makes its rounded thumbnail.
pub fn ensure_thumb(client: &Client, id: &str, size: u32, thumb: u32, radius: f32) -> Result<PathBuf, String> {
    let cover = get(client, id, size)?;
    rounded_thumb(&cover, thumb, radius)
}

/// Returns the cached file, fetching it first if needed.
pub fn get(client: &Client, id: &str, size: u32) -> Result<PathBuf, String> {
    let path = path(id, size);
    if !path.exists() {
        let bytes = client.cover_art(id, size)?;
        let tmp = path.with_extension("part");
        fs::write(&tmp, &bytes).map_err(|e| e.to_string())?;
        fs::rename(&tmp, &path).map_err(|e| e.to_string())?;
    }
    Ok(path)
}

pub fn file_url(path: &std::path::Path) -> String {
    file_url_of(&path.display().to_string())
}

/// A Windows path starts with its drive and uses backslashes; "file://C:\…"
/// names a host "C:" and loads nothing, so it becomes "file:///C:/…".
fn file_url_of(path: &str) -> String {
    if cfg!(windows) {
        format!("file:///{}", path.replace('\\', "/"))
    } else {
        format!("file://{path}")
    }
}

/// A small thumbnail with its corners already cut round, as PNG next to the
/// cached cover. List rows show it as a plain image: rounding each row's
/// cover in a shader made rows slow to create while scrolling.
///
/// `size` is the pixel size of the thumbnail (twice the shown size, for
/// HiDPI), `radius` the corner radius at that size.
pub fn rounded_thumb(cover: &std::path::Path, size: u32, radius: f32) -> Result<PathBuf, String> {
    let out = thumb_name(cover, size, radius);
    if out.exists() {
        return Ok(out);
    }
    // Cache files have no extension, so the format comes from the content.
    let img = image::ImageReader::open(cover)
        .and_then(|r| r.with_guessed_format())
        .map_err(|e| e.to_string())?
        .decode()
        .map_err(|e| e.to_string())?;
    let mut thumb = img
        .resize_to_fill(size, size, image::imageops::FilterType::Lanczos3)
        .to_rgba8();
    let s = size as f32;
    for (x, y, px) in thumb.enumerate_pixels_mut() {
        // Signed distance from the pixel center to the rounded square's
        // edge; one pixel of soft edge gives the anti-aliasing.
        let (cx, cy) = (x as f32 + 0.5, y as f32 + 0.5);
        let qx = (cx - s / 2.0).abs() - (s / 2.0 - radius);
        let qy = (cy - s / 2.0).abs() - (s / 2.0 - radius);
        let outside = (qx.max(0.0).powi(2) + qy.max(0.0).powi(2)).sqrt() + qx.max(qy).min(0.0) - radius;
        let coverage = (0.5 - outside).clamp(0.0, 1.0);
        px[3] = (px[3] as f32 * coverage).round() as u8;
    }
    let tmp = out.with_extension("part");
    thumb
        .save_with_format(&tmp, image::ImageFormat::Png)
        .map_err(|e| e.to_string())?;
    fs::rename(&tmp, &out).map_err(|e| e.to_string())?;
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::{file_url_of, is_cached_size_of};

    #[test]
    #[cfg(windows)]
    fn windows_paths_become_three_slash_urls() {
        assert_eq!(
            file_url_of(r"C:\Users\me\AppData\Local\prism\covers\al-1-300"),
            "file:///C:/Users/me/AppData/Local/prism/covers/al-1-300"
        );
    }

    #[test]
    #[cfg(not(windows))]
    fn unix_paths_keep_their_leading_slash() {
        assert_eq!(
            file_url_of("/home/me/.cache/prism/covers/al-1-300"),
            "file:///home/me/.cache/prism/covers/al-1-300"
        );
    }

    #[test]
    fn matches_only_the_cover_own_files() {
        assert!(is_cached_size_of("pl-1-128", "pl-1"));
        assert!(is_cached_size_of("pl-1-300-r96-12.png", "pl-1"));
        assert!(!is_cached_size_of("pl-1-2-128", "pl-1"));
        assert!(!is_cached_size_of("pl-12-128", "pl-1"));
        assert!(!is_cached_size_of("pl-1.stamp", "pl-1"));
    }
}
