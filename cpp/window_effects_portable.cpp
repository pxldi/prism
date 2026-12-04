// window_effects.h for systems without KWin (Windows for now). There is no
// blur behind the window, so the QML draws it opaque, and plain Qt calls
// stand in for the KWin scripts.

#include "prism/window_effects.h"

#include <QtGui/QGuiApplication>
#include <QtGui/QIcon>
#include <QtGui/QScreen>
#include <QtGui/QWindow>
#include <QtQuick/QQuickWindow>

namespace prism {

void enable_blur_behind(bool, int) {}

bool blur_available()
{
    return false;
}

// The frameless window goes without a shadow here for now.
void set_window_shadow(int, bool) {}

void use_alpha_buffer()
{
    // The rounded corners still need the alpha channel.
    QQuickWindow::setDefaultAlphaBuffer(true);
    QGuiApplication::setDesktopFileName(QStringLiteral("dev.pxldi.prism"));
}

void keep_above(const QString &caption, bool above, bool place)
{
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        if (window->title() != caption) {
            continue;
        }
        window->setFlag(Qt::WindowStaysOnTopHint, above);
        if (place && window->screen()) {
            const QRect area = window->screen()->availableGeometry();
            window->setPosition(area.right() - window->width() - 24, area.bottom() - window->height() - 24);
        }
    }
}

void raise_window(const QString &except)
{
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        if (window->title() == except || !window->isVisible()) {
            continue;
        }
        if (window->windowStates() & Qt::WindowMinimized) {
            window->setWindowStates(window->windowStates() & ~Qt::WindowMinimized);
        }
        window->raise();
        window->requestActivate();
    }
}

void set_app_icon()
{
    QGuiApplication::setWindowIcon(QIcon(QStringLiteral(":/qt/qml/dev/pxldi/prism/icons/dev.pxldi.prism.png")));
}

}
