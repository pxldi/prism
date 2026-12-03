<p align="center">
  <img src="data/icons/dev.pxldi.prism.svg" width="168" alt="prism icon">
</p>

<h1 align="center">prism</h1>

A music player for Subsonic servers on the Linux desktop. It looks like
Spotify, with panels of frosted glass over a backdrop drawn from the cover's
colors.

prism is built for KDE Plasma on Wayland and plays from any OpenSubsonic
server. It is developed against an Aurral server.

![Home](docs/screenshots/home.webp)

## Features

- **Pages:** Home, albums, playlists, Liked Songs (sorted by the date you
  liked them), artists and search. Back and forward work through the header
  arrows, the mouse side buttons and Alt+Left/Right.
- **Library sidebar:** playlists, liked albums and liked artists, newest
  first, with filters for each kind.
- **Playback** through libmpv: gapless, album ReplayGain, every codec mpv
  plays. Shuffle, repeat, a queue panel, Play next and Add to queue.
- **Right-click menu** on any song, album, playlist or artist: play, queue,
  add to a playlist, like, go to the artist or album.
- **Scrobbling:** plays and "now playing" reach the server with `scrobble`,
  and the queue is saved with `savePlayQueue` while playing and on pause.
- **Picks up where you stopped:** at startup the server's saved queue comes
  back paused at its position, with your volume, shuffle and repeat.
- **Desktop integration:** MPRIS for media keys and the Plasma media widget,
  and a frameless window with its own controls and shadow.

| | |
|---|---|
| ![Album page](docs/screenshots/album.webp) | ![Right-click menu](docs/screenshots/menu.webp) |
| ![Artist page](docs/screenshots/artist.webp) | ![Search](docs/screenshots/search.webp) |
| ![Queue panel](docs/screenshots/queue.webp) | |

## Stack

| Part | Choice |
|---|---|
| UI | Qt 6 Quick/QML, with GLSL shaders for the glass and the backdrop |
| Core | Rust, bound to QML with [cxx-qt](https://github.com/KDAB/cxx-qt) 0.10 |
| Playback | libmpv through the `libmpv2` crate |
| Server | Subsonic / OpenSubsonic REST API over `reqwest` (rustls) |
| Login | Secret Service keyring (`keyring-core`, `zbus-secret-service-keyring-store`) |
| Media keys | MPRIS over D-Bus (`mpris-server`) |
| Window | KWindowSystem (KF6) for the window shadow |
| Rendering | Qt RHI on Vulkan by default |

## Architecture

```mermaid
flowchart LR
    subgraph QML["QML (layout, animation, effects)"]
        Main["Main.qml<br/>pages, history, menu"]
        Pages["AlbumPage · HomePage<br/>SearchPage · Sidebar<br/>PlayerBar · QueuePanel"]
        Glass["GlassPanel + shaders<br/>mesh · glass · edge"]
    end

    subgraph Rust["Rust core"]
        Bridge["bridge.rs<br/>Backend QObject"]
        Subsonic["subsonic.rs<br/>API client"]
        Player["player.rs<br/>libmpv"]
        Session["playback.rs<br/>scrobble + saved queue"]
        Covers["covers.rs + palette.rs<br/>cache, thumbnails, colors"]
        Mpris["mpris.rs"]
        Creds["credentials.rs + state.rs"]
    end

    Main <-->|"properties, invokables (cxx-qt)"| Bridge
    Pages --> Main
    Glass --> Pages
    Bridge --> Subsonic --> Server[("Subsonic server")]
    Bridge --> Player --> Mpv[("libmpv")]
    Bridge --> Session --> Subsonic
    Bridge --> Covers --> Subsonic
    Bridge <--> Mpris <--> DBus[("D-Bus")]
    Bridge --> Creds --> Keyring[("Secret Service")]
```

Rust owns everything with state: the Subsonic client, playback, the queue,
the cover cache and the settings. QML owns layout, animation and effects
only. One `Backend` object in `src/bridge.rs` connects the two. QML reads
its properties (the page on screen, the queue, the song playing) and calls
its invokables (play, queue, like, open a page).

Network calls run on worker threads and hand their results back to the GUI
thread through cxx-qt's `qt_thread().queue`. mpv runs on its own event
thread and MPRIS on a small Tokio runtime. Both report into `Backend` the
same way.

`src/playback.rs` decides what the server hears. It has no I/O, so its rules
are unit-tested: a play counts after half the song or 4 minutes, the queue is
saved every 5 seconds while playing, and a song restored paused is not
reported until it plays.

The look comes from three pieces. A mesh gradient of the cover's colors is
drawn by a shader with dithering. One shared blurred copy of the scene feeds
every glass panel. Each panel draws an edge on top. Covers are rounded and
scaled on disk once, so list rows stay cheap to create while scrolling.

## Building

prism needs Qt 6.12, KF6 KWindowSystem and libmpv. On Arch Linux:

```sh
sudo pacman -S --needed rust clang cmake ninja pkgconf \
    qt6-base qt6-declarative qt6-shadertools qt6-svg qt6-tools \
    kwindowsystem mpv
cargo build --release
```

Log in once from a terminal. The server URL, username and password go to
the Secret Service keyring, never to a file:

```sh
target/release/prism login
target/release/prism check
target/release/prism
```

`prism check` tests the login. `prism api <method> [key=value ...]` prints a
read-only API call's answer, which helps when a server behaves differently.

To start prism from the launcher, with its icon in the task bar, install
the desktop entry and the icon:

```sh
install -Dm755 target/release/prism ~/.local/bin/prism
install -Dm644 data/dev.pxldi.prism.desktop ~/.local/share/applications/dev.pxldi.prism.desktop
install -Dm644 data/icons/dev.pxldi.prism.svg ~/.local/share/icons/hicolor/scalable/apps/dev.pxldi.prism.svg
```

## Development

- `tools/shot out.png` starts prism in a nested headless KWin at a fixed
  window size and saves a screenshot. Options like `START=home`, `SEARCH=…`
  and `MENU=sub` are listed at the top of the script. The screenshots above
  were taken with it.
- Tests that play music set `PRISM_AO=null` (no sound),
  `PRISM_DRY_REPORTS=1` (nothing sent to the server) and `PRISM_STATE` (a
  state file of their own).
- CI builds in an Arch Linux container and checks rustfmt, clippy, the unit
  tests and that commit subjects follow
  [Conventional Commits](https://www.conventionalcommits.org).

## License

prism is free software under the [GNU General Public License v3.0](LICENSE).
