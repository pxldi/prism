# Working on prism

prism is a desktop music player for Subsonic servers, in the style of
Spotify, with a "liquid glass" look. It targets Linux only, on KDE Plasma
(Wayland). The owner's server is Aurral; any OpenSubsonic server should work.

## Decisions already made

- **UI: Qt 6 Quick/QML.** Chosen over Iced, GPUI and Makepad because Qt Quick
  ships live blur (`QtQuick.Effects` `MultiEffect`), custom shaders
  (`ShaderEffect`) and KWin blur-behind (KWindowSystem `KWindowEffects`) out of
  the box. No Qt Widgets.
- **Core: Rust**, bound to QML with cxx-qt. Rust owns the Subsonic client,
  playback, the queue, the cover cache and settings. QML owns layout,
  animation and effects only.
- **Playback: libmpv** (gapless, ReplayGain, every codec). Not QtMultimedia.
- **Media keys / desktop integration: MPRIS** over D-Bus.
- No Electron, no WebView, no Tauri.

## Toolchain on this machine (all installed, Arch/CachyOS)

- Qt 6.12.1: qt6-base, qt6-declarative, qt6-shadertools, qt6-svg,
  qt6-imageformats, qt6-wayland, qt6-tools. `qmake6` is on PATH; `qmllint`,
  `qmlformat`, `qmlls`, `qmltc` are in `/usr/lib/qt6/bin`.
- kwindowsystem 6.32 (KF6), Plasma/KWin 6.8.3.
- libmpv 0.42 (`/usr/lib/libmpv.so.2`).
- Rust 1.99, cmake 4.5, ninja, clang 23, pkgconf.
- Crates at setup time (2026-12-03): cxx-qt / cxx-qt-lib / cxx-qt-build
  0.10.0, libmpv2 7.0.1, reqwest 0.13.5. Pin exact versions in Cargo.toml.

## Subsonic facts that matter here

- Use OpenSubsonic where the server supports it (`getOpenSubsonicExtensions`).
- Favorites come from `getStarred2`; every item carries a `starred`
  timestamp, so "sort by date added" works client-side.
- Save the play queue (`savePlayQueue`) while playing and on pause. The
  owner's Discord presence service reads it to detect pauses.
- Report playback with `scrobble` (submission=false for now playing, true at
  the end). Aurral 3.2.0 does not implement `reportPlayback`.
- Auth: token auth (`t` + `s`) may fail on Aurral until the account has
  logged in with a password once; support `p=enc:` as a fallback.

## Conventions

- Conventional Commits. Branch per change, PR, merge after CI.
- Code comments say why, in one or two sentences.
- Never commit server URLs with credentials, tokens or passwords. Settings
  with secrets go to the system keyring (Secret Service), not to a file.
- Heavy commands (full builds, test suites) run as `heavy <command>`.
- Never chain `cd <dir>` with another command in one shell call.

## Seeing the UI

Build a screenshot helper early (`tools/shot`) that starts the app on a
fixed window size, waits, and saves a PNG, so every visual change can be
checked from a session.
