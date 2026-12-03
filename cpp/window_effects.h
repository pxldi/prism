#pragma once

namespace prism {

// Asks KWin to blur what lies behind every top-level window of the app.
void enable_blur_behind(bool enable);

// Must run before the first QQuickWindow exists, or the window gets no alpha
// channel and KWin's blur stays hidden behind an opaque surface. Also sets
// the Wayland app_id.
void use_alpha_buffer();

}
