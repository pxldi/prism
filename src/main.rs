// A GUI program on Windows, so starting prism from Explorer or the Start
// menu opens no console window; see console.rs for the subcommands.
#![cfg_attr(windows, windows_subsystem = "windows")]

// capture, mpris, runner and tray speak PipeWire or D-Bus. Elsewhere
// src/stubs stands in with the same API, so the bridge needs no cfg.
mod bridge;
#[cfg_attr(not(target_os = "linux"), path = "stubs/capture.rs")]
mod capture;
mod cli;
#[cfg(windows)]
mod console;
mod covers;
mod credentials;
mod lyrics;
#[cfg_attr(not(target_os = "linux"), path = "stubs/mpris.rs")]
mod mpris;
mod palette;
mod playback;
mod player;
#[cfg_attr(not(target_os = "linux"), path = "stubs/runner.rs")]
mod runner;
// Without the PipeWire capture only Frame is used.
#[cfg_attr(not(target_os = "linux"), allow(dead_code))]
mod spectrum;
mod state;
mod subsonic;
#[cfg_attr(not(target_os = "linux"), path = "stubs/tray.rs")]
mod tray;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QUrl};

fn main() {
    #[cfg(windows)]
    {
        if std::env::args().nth(1).is_some() {
            console::attach();
        }
        console::log_panics();
    }
    match std::env::args().nth(1).as_deref() {
        Some("login") => exit_with(cli::login()),
        Some("check") => exit_with(cli::check()),
        Some("api") => exit_with(cli::api(&std::env::args().skip(2).collect::<Vec<_>>())),
        Some("cover") => exit_with(cli::cover(
            std::env::args().nth(2).as_deref(),
            std::env::args().nth(3).as_deref(),
        )),
        Some("lyrics") => exit_with(cli::lyrics(std::env::args().nth(2).as_deref())),
        Some("--version" | "-V") => println!("prism {}", env!("CARGO_PKG_VERSION")),
        _ => run_gui(),
    }
}

fn exit_with(result: Result<(), String>) {
    if let Err(e) = result {
        eprintln!("error: {e}");
        std::process::exit(1);
    }
}

fn run_gui() {
    // Qt's default driver advances animations by one assumed vsync interval
    // per frame, so a dropped frame on the owner's 144 Hz screens makes
    // motion step. The simple driver follows elapsed time instead.
    if std::env::var_os("QSG_USE_SIMPLE_ANIMATION_DRIVER").is_none() {
        // SAFETY: runs before Qt or any other thread starts.
        unsafe { std::env::set_var("QSG_USE_SIMPLE_ANIMATION_DRIVER", "1") };
    }
    // Vulkan instead of Qt's default OpenGL ES. On the owner's NVIDIA card
    // under KWin, frames took well under 1 ms of CPU and 0.25 ms of GPU, yet
    // some still missed the 144 Hz deadline; frame pacing through EGL is the
    // part left. QSG_RHI_BACKEND still picks another backend.
    // Windows keeps Qt's default there, Direct3D.
    if cfg!(target_os = "linux") && std::env::var_os("QSG_RHI_BACKEND").is_none() {
        // SAFETY: runs before Qt or any other thread starts.
        unsafe { std::env::set_var("QSG_RHI_BACKEND", "vulkan") };
    }
    bridge::qobject::use_alpha_buffer();
    let mut app = QGuiApplication::new();
    bridge::qobject::set_app_icon();
    let mut engine = QQmlApplicationEngine::new();

    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("qrc:/qt/qml/dev/pxldi/prism/qml/Main.qml"));
    }

    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
