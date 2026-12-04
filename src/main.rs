mod bridge;
mod capture;
mod cli;
mod covers;
mod credentials;
mod lyrics;
mod mpris;
mod palette;
mod playback;
mod player;
mod runner;
mod spectrum;
mod state;
mod subsonic;
mod tray;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QUrl};

fn main() {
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
    if std::env::var_os("QSG_RHI_BACKEND").is_none() {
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
