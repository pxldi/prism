//! Terminal commands. `prism login` exists so the password is typed into a
//! hidden prompt and goes straight into the keyring.

use std::io::{self, BufRead, Write};

use crate::credentials::{self, Credentials};
use crate::subsonic::Client;

pub fn login() -> Result<(), String> {
    let existing = credentials::load().ok().flatten();
    let url = prompt("Server URL", existing.as_ref().map(|c| c.url.as_str()))?;
    let username = prompt("Username", existing.as_ref().map(|c| c.username.as_str()))?;
    let password = rpassword::prompt_password("Password: ").map_err(|e| e.to_string())?;
    let creds = Credentials {
        url: url.trim_end_matches('/').to_string(),
        username,
        password,
    };

    print!("Checking login... ");
    io::stdout().flush().ok();
    Client::new(creds.clone()).ping()?;
    println!("ok");

    credentials::store(&creds)?;
    println!("Saved to the keyring (service \"prism\").");
    Ok(())
}

/// Prints what the GUI would load, to debug the server side without Qt.
pub fn check() -> Result<(), String> {
    let creds = credentials::load()?.ok_or("no login stored, run `prism login`")?;
    let client = Client::new(creds);
    client.ping()?;
    let albums = client.album_list("newest", 10)?;
    for a in &albums {
        println!("{}  {} - {} ({:?})", a.id, a.artist, a.name, a.year);
    }
    if let Some(first) = albums.first() {
        let album = client.album(&first.id)?;
        println!("\n{} - {}: {} songs", album.artist, album.name, album.song.len());
    }
    let mut liked = client.starred_songs()?;
    liked.sort_by(|a, b| b.starred.cmp(&a.starred));
    println!("\nLiked songs: {}", liked.len());
    for s in liked.iter().take(5) {
        println!("  {}  {} - {}", s.starred.as_deref().unwrap_or("?"), s.artist, s.title);
    }
    println!("\nCover colors (accent | mesh):");
    for a in albums.iter().take(8) {
        let Some(id) = a.cover_art.as_deref() else { continue };
        let path = crate::covers::get(&client, id, 1000)?;
        let pal = crate::palette::from_image(&std::fs::read(&path).map_err(|e| e.to_string())?);
        let hex = |c: [u8; 3]| format!("#{:02x}{:02x}{:02x}", c[0], c[1], c[2]);
        let mesh: Vec<_> = pal.colors.iter().map(|c| hex(*c)).collect();
        println!("{:<40} {} | {}", a.name, hex(pal.accent), mesh.join(" "));
    }
    Ok(())
}

fn prompt(label: &str, default: Option<&str>) -> Result<String, String> {
    match default {
        Some(d) => print!("{label} [{d}]: "),
        None => print!("{label}: "),
    }
    io::stdout().flush().ok();
    let mut line = String::new();
    io::stdin().lock().read_line(&mut line).map_err(|e| e.to_string())?;
    let line = line.trim();
    match (line.is_empty(), default) {
        (true, Some(d)) => Ok(d.to_string()),
        (true, None) => Err(format!("{label} is required")),
        (false, _) => Ok(line.to_string()),
    }
}

/// `prism api <method> [key=value ...]`: prints the server's answer, for
/// looking at what a server returns. Only `get*` and `search*` methods, so
/// it cannot change anything on the server.
pub fn api(args: &[String]) -> Result<(), String> {
    let method = args.first().ok_or("usage: prism api <method> [key=value ...]")?;
    if !method.starts_with("get") && !method.starts_with("search") {
        return Err("only get* and search* methods".into());
    }
    let pairs: Vec<(String, String)> = args[1..]
        .iter()
        .filter_map(|a| a.split_once('=').map(|(k, v)| (k.to_string(), v.to_string())))
        .collect();
    let params: Vec<(&str, &str)> = pairs.iter().map(|(k, v)| (k.as_str(), v.as_str())).collect();
    let creds = credentials::load()?.ok_or("no login stored, run `prism login`")?;
    let value = Client::new(creds).raw(method, &params)?;
    println!("{}", serde_json::to_string_pretty(&value).unwrap_or_default());
    Ok(())
}

/// `prism lyrics <song id>`: finds a song's lyrics the way the app does and
/// prints where they came from and how they start.
pub fn lyrics(id: Option<&str>) -> Result<(), String> {
    let id = id.ok_or("usage: prism lyrics <song id>")?;
    let creds = credentials::load()?.ok_or("no login stored, run `prism login`")?;
    let client = Client::new(creds);
    let song = client.song(id)?;
    let found = crate::lyrics::find(&client, &song, true);
    println!(
        "{} - {}: {} lines from {}{}",
        song.artist,
        song.title,
        found.lines.len(),
        if found.source.is_empty() {
            "nowhere"
        } else {
            &found.source
        },
        if found.synced { ", synced" } else { "" }
    );
    for line in found.lines.iter().take(4) {
        println!(
            "  {:>8} {}",
            line.ms
                .map(|m| format!("{:.1}s", m as f64 / 1000.0))
                .unwrap_or_default(),
            line.text
        );
    }
    Ok(())
}

/// `prism cover <cover id> [size]`: fetches a cover from the server, without
/// the cache, and prints how long it took and how big it is.
pub fn cover(id: Option<&str>, size: Option<&str>) -> Result<(), String> {
    let id = id.ok_or("usage: prism cover <cover id> [size]")?;
    let size: u32 = size.unwrap_or("300").parse().map_err(|_| "size must be a number")?;
    let creds = credentials::load()?.ok_or("no login stored, run `prism login`")?;
    let client = Client::new(creds);
    let t = std::time::Instant::now();
    let bytes = client.cover_art(id, size)?;
    println!(
        "{} ms, {} KB, {size} px: {id}",
        t.elapsed().as_millis(),
        bytes.len() / 1024
    );
    Ok(())
}
