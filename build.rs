use std::path::PathBuf;
use std::process::Command;

use cxx_qt_build::{CxxQtBuilder, QResource, QResources, QmlFile, QmlModule};
use qt_build_utils::QResourceFile;

fn main() {
    let qml = [
        "qml/Main.qml",
        "qml/GlassPanel.qml",
        "qml/Sidebar.qml",
        "qml/AlbumPage.qml",
        "qml/PlayerBar.qml",
        "qml/TrackRow.qml",
        "qml/Backdrop.qml",
        "qml/MeshGradient.qml",
        "qml/IconButton.qml",
        "qml/RoundImage.qml",
        "qml/SvgIcon.qml",
        "qml/QueuePanel.qml",
        "qml/LinkText.qml",
        "qml/ArtistLinks.qml",
        "qml/Cards.qml",
        "qml/GenreTile.qml",
        "qml/SearchPage.qml",
        "qml/SongInfoDialog.qml",
        "qml/HomePage.qml",
        "qml/NavArrows.qml",
        "qml/PlayButton.qml",
        "qml/PlayingBars.qml",
        "qml/Visualizer.qml",
        "qml/Galaxy.qml",
        "qml/Blur.qml",
        "qml/MiniPlayer.qml",
        "qml/ContextMenu.qml",
        "qml/ConfirmDialog.qml",
        "qml/LyricsView.qml",
        "qml/NowPlayingStage.qml",
        "qml/LineSlider.qml",
        "qml/LikeButton.qml",
        "qml/LoginPage.qml",
        "qml/SettingsPage.qml",
        "qml/TopBar.qml",
        "qml/WindowButtons.qml",
        "qml/ResizeEdges.qml",
        "qml/ScrollBar.qml",
        "qml/SmoothScroll.qml",
    ];

    let shaders = compile_shaders(&[
        "lens.frag",
        "edge.frag",
        "dither.frag",
        "mesh.frag",
        "glass.frag",
        "round.frag",
        "liquid.frag",
        "galaxy.vert",
        "galaxy.frag",
        "core.frag",
        "trapnation.frag",
        "ncs.vert",
        "ncs.frag",
        "ncsglow.frag",
        "blur.frag",
        "bloom.frag",
    ]);

    // KWindowSystem ships no pkg-config file, only CMake config, so its
    // include path and library are named here directly.
    println!("cargo::rustc-link-lib=KF6WindowSystem");
    // The app icon, for the window: KWin shows it in the task bar. A PNG,
    // since QtSvg cannot draw the SVG's clip paths and filters.
    let icon = "data/icons/hicolor/256x256/apps/dev.pxldi.prism.png";
    println!("cargo:rerun-if-changed={icon}");
    let mut resources = shaders;
    resources
        .push(QResourceFile::new(format!("{}/{icon}", env!("CARGO_MANIFEST_DIR"))).alias("icons/dev.pxldi.prism.png"));
    let builder = CxxQtBuilder::new_qml_module(
        QmlModule::new("dev.pxldi.prism")
            .qml_files(qml)
            .qml_file(QmlFile::from("qml/Theme.qml").singleton(true))
            .qml_file(QmlFile::from("qml/Icons.qml").singleton(true))
            .qml_file(QmlFile::from("qml/Menus.qml").singleton(true))
            .qml_file(QmlFile::from("qml/SleepTimer.qml").singleton(true))
            .qml_file(QmlFile::from("qml/SongDrag.qml").singleton(true)),
    )
    .files(["src/bridge.rs"])
    .qt_module("Gui")
    .qt_module("Quick")
    .qt_module("DBus")
    .include_dir("cpp")
    .cpp_file("cpp/window_effects.cpp")
    .qrc_resources(QResources::new().resource(QResource::new().files(resources)));
    // SAFETY: only adds an include path to the C++ compiler.
    let builder = unsafe {
        builder.cc_builder(|cc| {
            cc.include("/usr/include/KF6/KWindowSystem");
        })
    };
    builder.build();
}

/// Bakes GLSL shaders into .qsb files with Qt's shader baker. They land in
/// OUT_DIR and are served as qrc:/qt/qml/dev/pxldi/prism/shaders/<name>.qsb.
fn compile_shaders(names: &[&str]) -> Vec<QResourceFile> {
    let out = PathBuf::from(std::env::var("OUT_DIR").unwrap()).join("shaders");
    std::fs::create_dir_all(&out).unwrap();
    let qsb = std::env::var("QSB").unwrap_or_else(|_| "/usr/lib/qt6/bin/qsb".into());
    names
        .iter()
        .map(|name| {
            let src = PathBuf::from("shaders").join(name);
            println!("cargo::rerun-if-changed={}", src.display());
            let dst = out.join(format!("{name}.qsb"));
            let status = Command::new(&qsb)
                .args(["--glsl", "100es,120,150", "--hlsl", "50", "--msl", "12", "-o"])
                .arg(&dst)
                .arg(&src)
                .status()
                .expect("run qsb");
            assert!(status.success(), "qsb failed for {name}");
            QResourceFile::new(&dst).alias(format!("shaders/{name}.qsb"))
        })
        .collect()
}
