#include "prism/window_effects.h"

#include <KWindowEffects>
#include <QtGui/QGuiApplication>
#include <QtGui/QWindow>
#include <QtQuick/QQuickWindow>

namespace prism {

void enable_blur_behind(bool enable)
{
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        KWindowEffects::enableBlurBehind(window, enable);
    }
}

void use_alpha_buffer()
{
    QQuickWindow::setDefaultAlphaBuffer(true);
}

}
