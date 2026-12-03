mod bridge;
mod cli;
mod covers;
mod credentials;
mod palette;
mod subsonic;

use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QUrl};

fn main() {
    match std::env::args().nth(1).as_deref() {
        Some("login") => exit_with(cli::login()),
        Some("check") => exit_with(cli::check()),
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
    bridge::qobject::use_alpha_buffer();
    let mut app = QGuiApplication::new();
    let mut engine = QQmlApplicationEngine::new();

    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from("qrc:/qt/qml/dev/pxldi/prism/qml/Main.qml"));
    }

    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
