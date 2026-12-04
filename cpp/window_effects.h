#pragma once

#include <QtCore/QString>

namespace prism {

// Asks KWin to blur what lies behind every top-level window of the app,
// inside a rounded rectangle with corners of `radius` px.
void enable_blur_behind(bool enable, int radius);

// Whether the compositor blurs behind windows (KWin with its Blur effect on).
bool blur_available();

// Draws a soft shadow behind every top-level window through KWin's shadow
// protocol, for a frameless window with corners of `radius` px. KWin draws
// none for frameless windows. `enable = false` removes it (maximized).
void set_window_shadow(int radius, bool enable);

// Must run before the first QQuickWindow exists, or the window gets no alpha
// channel and KWin's blur stays hidden behind an opaque surface. Also sets
// the Wayland app_id.
void use_alpha_buffer();

// Sets the window icon; call after the QGuiApplication exists.
void set_app_icon();

// Keeps prism's window titled `caption` above other windows, or lets it go;
// `place` also moves it to the bottom right of its screen. Qt's stay-on-top
// flag does not reach KWin on Wayland, so a one-off KWin script does this.
void keep_above(const QString &caption, bool above, bool place);

// Brings prism's main window (every window not titled `except`) to the
// front, restoring it when minimized.
void raise_window(const QString &except);

}
