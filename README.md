<p align="center">
  <img src="data/icons/dev.pxldi.prism.svg" width="168" alt="prism icon">
</p>

<h1 align="center">prism</h1>

A music player for Subsonic servers on the Linux desktop. It looks like
Spotify, with panels of frosted glass over a backdrop drawn from the cover's
colors.

prism is built for KDE Plasma on Wayland and plays from any OpenSubsonic
server. It is developed against [Aurral](https://github.com/lklynet/aurral).

![Home](docs/screenshots/home.webp)

## Features

### Your library, laid out like Spotify

Home, albums, playlists, Liked Songs (sorted by the date you liked them),
artists and search. The sidebar lists your playlists, liked albums and liked
artists, newest first, with a filter for each kind. It collapses to a strip
of icons and covers (Alt+Shift+S) and stays that way. Back and forward work
through the header arrows, the mouse side buttons and Alt+Left/Right.
Changes made in other clients show up when you come back to the window.
An empty search shows your library's biggest genres as tiles. A genre
opens a random mix of its songs and all its albums, newest first.

![Album page while playing](docs/screenshots/album.webp)

### Now playing and lyrics

A click on the player, away from its buttons, grows it into the now-playing
screen: the cover large, the song's controls under it, and a panel with the
lyrics, what comes next and the artist. Esc, the arrow at the top or the
back button closes it again. The mic button opens it on the lyrics. Synced
lines light up as they are sung and the panel follows them; a click on a
line jumps there. prism asks your server first and, for songs it has none for,
[LRCLIB](https://lrclib.net), the way [Feishin](https://github.com/jeffvli/feishin) does. That lookup can be
turned off in Settings.

![The now-playing screen with synced lyrics](docs/screenshots/lyrics.webp)

Behind the cover a visualizer moves with the music, in one of three styles
picked in Settings:

- **Galaxy**, the default: a spiral disc of dots in the cover's colors, with
  a ring that wraps around the cover and stars flying past.
- **Trap Nation**: the cover in a circle, with rainbow wings that follow the
  bass.
- **NCS**: a glowing orb of dots, after the NCS channel.

It listens to what prism plays through PipeWire and delays the sound by
50 ms, so the picture lands with the beat.

### Playback and the queue

prism plays through libmpv: gapless, with ReplayGain and every codec mpv
knows. The queue panel shows what comes next; drag songs to reorder them,
remove them or clear the rest. Right-click any song, album, playlist or
artist to play it next, add it to the queue or to a playlist, like it, or go
to its artist or album. Plays and "now playing" reach the server with
`scrobble`, and at startup the saved queue comes back paused where you
stopped.

Pause, play and skip fade briefly. In Settings, a crossfade of 2 to 12
seconds blends the end of each song into the next; songs that run into each
other on an album still play without a gap.

Settings has a 10-band equalizer with presets. Boosts turn the whole song
down by as much, so nothing clips.

The moon button in the player sets a sleep timer: stop in 15 to 90 minutes
or after the current song. The music fades out before it stops.

While prism is in the background, each new song shows a desktop
notification with its cover. Settings turns it off.

The tray icon shows what is playing. A click shows or hides the window, a
middle click pauses, and its menu has the player controls, the mini player
and Quit. With "Keep playing in the tray" on, closing the window hides it.

While prism runs, KRunner (Alt+Space) finds songs, albums and artists from
the server. Enter plays one; its buttons play it next or add it to the
queue. `tools/install` sets up the plugin.

The mini player (Alt+Shift+M, or its button in the player) is a small
window with the cover and the controls that stays above other windows.
prism asks KWin for that through a short KWin script, since Wayland gives
apps no way to do it themselves.

![Liked Songs scrolled, with the top bar docked and the queue panel open](docs/screenshots/queue.webp)

### Playlists

Create a playlist from the sidebar or from any song or album, rename it by
clicking its title, remove songs from it, or delete it. Drag a song onto
one of your playlists in the sidebar to add it. Ctrl+click, Shift+click and
Ctrl+A pick several songs; the menu and a drag then act on all of them.
"Song info" in a song's menu shows its format, bitrate, size, genres and
dates; for the playing song also the sample rate, channels and ReplayGain
tags mpv reads from the file.
"Save as playlist" in the queue panel keeps the queue as a playlist. Covers
the server redraws from the songs update by themselves.

![A playlist](docs/screenshots/playlist.webp)

### The look

Panels of frosted glass over a mesh of the cover's colors. The player is
liquid glass: what lies behind it is magnified and bent like through a thick
lens, text behind it frosts over, and bright covers are dimmed so the
controls stay readable. With KWin's Blur effect on, the window is
translucent and the desktop shows through.

### Desktop integration

A login page on first start, with the login kept in the Secret Service
keyring. Settings for ReplayGain, the output device, LRCLIB and
translucency. MPRIS for media keys and the Plasma media widget, and a
frameless window with its own controls and shadow.

## Stack

| Part | Choice |
|---|---|
| UI | Qt 6 Quick/QML, with GLSL shaders for the glass and the backdrop |
| Core | Rust, bound to QML with [cxx-qt](https://github.com/KDAB/cxx-qt) 0.10 |
| Playback | libmpv through the `libmpv2` crate |
| Server | Subsonic / OpenSubsonic REST API over `reqwest` (rustls) |
| Login | Secret Service keyring (`keyring-core`, `zbus-secret-service-keyring-store`) |
| Lyrics | the server's OpenSubsonic lyrics, then [LRCLIB](https://lrclib.net) |
| Media keys | MPRIS over D-Bus (`mpris-server`) |
| Window | KWindowSystem (KF6) for the window shadow |
| Visualizer | PipeWire capture (`pipewire`), an FFT (`realfft`), GLSL shaders |
| Rendering | Qt RHI on Vulkan by default |

## Architecture

```mermaid
flowchart LR
    subgraph QML["QML (layout, animation, effects)"]
        Main["Main.qml<br/>pages, history, menu"]
        Pages["AlbumPage · HomePage · SearchPage<br/>SettingsPage · LoginPage · NowPlayingStage<br/>Sidebar · PlayerBar · QueuePanel"]
        Glass["GlassPanel + shaders<br/>mesh · glass · liquid · edge"]
    end

    subgraph Rust["Rust core"]
        Bridge["bridge.rs<br/>Backend QObject"]
        Subsonic["subsonic.rs<br/>API client"]
        Player["player.rs<br/>libmpv"]
        Session["playback.rs<br/>scrobble + saved queue"]
        Covers["covers.rs + palette.rs<br/>cache, thumbnails, colors"]
        Lyrics["lyrics.rs<br/>server, then LRCLIB"]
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
    Bridge --> Lyrics --> LRCLIB[("LRCLIB")]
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

The look comes from a few shaders. A mesh gradient of the cover's colors is
drawn with dithering. The scene is captured once per frame, and one blurred
copy of it feeds every glass panel; the player's liquid glass reads the sharp
and the blurred copy and bends them. Each panel draws an edge on top. Covers
are rounded and scaled on disk once, so list rows stay cheap to create while
scrolling.

## Building

prism needs Qt 6.12, KF6 KWindowSystem, libmpv and PipeWire. On Arch Linux:

```sh
sudo pacman -S --needed rust clang cmake ninja pkgconf \
    qt6-base qt6-declarative qt6-shadertools qt6-svg qt6-tools \
    kwindowsystem mpv libpipewire
cargo build --release
```

On first start prism asks for your server, username and password, checks
them and keeps them in the Secret Service keyring, never in a file. The same
works from a terminal with `prism login`; `prism check` tests the login,
`prism lyrics <song id>` shows where a song's lyrics come from, and
`prism api <method> [key=value ...]` prints a read-only API call's answer,
which helps when a server behaves differently.

To start prism from the launcher, install it for your user. `tools/install`
builds the release, puts the binary in `~/.local/bin` and the desktop entry
and icon under `~/.local/share`. With `--pin` it also pins prism to the task
bar on your primary screen:

```sh
tools/install --pin
```

### Windows (experimental)

prism also builds on Windows, without the parts that need KDE, D-Bus or
PipeWire: no blur behind the window, no window shadow, no tray icon, no
media keys or song notifications, no KRunner and no visualizer. The login
goes to the Windows Credential Manager. prism starts without a console
window there; `prism check`, `prism api` and the other subcommands still
print to the terminal they are run from, but log in through the app, not
`prism login`. CI builds it on every push and
leaves a ready-to-run zip (`prism-windows`) on the run's page.

To build it yourself you need Rust with the MSVC toolchain, Visual Studio's
C++ build tools, Qt 6.12 for MSVC 2022 with the Qt Shader Tools and Qt Image
Formats modules, and a libmpv build with an MSVC import library `mpv.lib`
(the `windows` job in `.github/workflows/build.yml` makes one from
[shinchiro's builds](https://github.com/shinchiro/mpv-winbuild-cmake)). With
Qt's `bin` folder on `PATH` and the folder holding `mpv.lib` in `LIB`:

```sh
cargo build --release
windeployqt --release --qmldir qml target/release/prism.exe
```

`libmpv-2.dll` goes next to `prism.exe`.

## Development

- `tools/shot out.png` starts prism in a nested headless KWin at a fixed
  window size and saves a screenshot. Options like `START=home`, `PLAY=1`,
  `MENU=lyrics` or `ACCOUNT=demo` are listed at the top of the script. The
  screenshots above were taken with it, as a sample user.
- `PRISM_ACCOUNT=<name>` keeps a second login under its own keyring entry,
  such as a sample user for screenshots.
- Tests that play music set `PRISM_AO=null` (no sound),
  `PRISM_DRY_REPORTS=1` (nothing sent to the server) and `PRISM_STATE` (a
  state file of their own).
- CI builds in an Arch Linux container and checks rustfmt, clippy, the unit
  tests and that commit subjects follow
  [Conventional Commits](https://www.conventionalcommits.org).
- Pushing a tag `vX.Y.Z` builds a release: a tarball with the binary, the
  desktop entry and the icons, and notes written by
  [git-cliff](https://github.com/orhun/git-cliff) from the commits since the
  previous tag (`cliff.toml`). Notes in `docs/releases/vX.Y.Z.md` are used
  instead when that file exists.

## Thanks and sources

- [Feishin](https://github.com/jeffvli/feishin), the self-hosted player prism
  grew out of. Its way of finding lyrics, the server first and then LRCLIB,
  is the model for prism's.
- [Aurral](https://github.com/lklynet/aurral), the server prism is built and
  tested against.
- [LRCLIB](https://lrclib.net), free synced lyrics for songs the server has
  none for.
- [spicetify-visualizer](https://github.com/Konsl/spicetify-visualizer) by
  Konsl (MIT), whose NCS orb the NCS style ports, and Stefan Gustavson's
  [webgl-noise](https://github.com/stegu/webgl-noise) (MIT) for its noise.
  The [Noctalia NCS plugin](https://github.com/BiparJoy/noctalia-ncs-visualizer)
  showed how to drive and light it.
- [OpenSubsonic](https://opensubsonic.netlify.app) and the
  [Subsonic API](https://www.subsonic.org/pages/api.jsp), which prism speaks.
- Apple's [Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/liquid-glass),
  the reference for the player's glass, and Spotify's desktop app, the model
  for the layout and the scrolling.
- Built with [Qt](https://www.qt.io), [cxx-qt](https://github.com/KDAB/cxx-qt),
  [mpv](https://mpv.io) through [libmpv2](https://docs.rs/libmpv2),
  [KWindowSystem](https://invent.kde.org/frameworks/kwindowsystem),
  [mpris-server](https://docs.rs/mpris-server), [reqwest](https://docs.rs/reqwest),
  [pipewire](https://docs.rs/pipewire), [realfft](https://docs.rs/realfft),
  [keyring-core](https://docs.rs/keyring-core) with
  [zbus-secret-service-keyring-store](https://docs.rs/zbus-secret-service-keyring-store)
  and [image](https://docs.rs/image). The icon is rendered with
  [resvg](https://github.com/linebender/resvg); the text is set in
  [Noto Sans](https://fonts.google.com/noto/specimen/Noto+Sans).

## License

prism is free software under the [GNU General Public License v3.0](LICENSE).
