use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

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
    ];

    // KWindowSystem ships no pkg-config file, only CMake config, so its
    // include path and library are named here directly.
    println!("cargo::rustc-link-lib=KF6WindowSystem");
    let builder = CxxQtBuilder::new_qml_module(QmlModule::new("dev.pxldi.prism")
        .qml_files(qml)
        .qml_file(QmlFile::from("qml/Theme.qml").singleton(true))
        .qml_file(QmlFile::from("qml/Icons.qml").singleton(true)))
        .files(["src/bridge.rs"])
        .qt_module("Gui")
        .qt_module("Quick")
        .include_dir("cpp")
        .cpp_file("cpp/window_effects.cpp");
    // SAFETY: only adds an include path to the C++ compiler.
    let builder = unsafe { builder.cc_builder(|cc| { cc.include("/usr/include/KF6/KWindowSystem"); }) };
    builder.build();
}
