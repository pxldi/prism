// window_effects.h for systems without KWin (Windows for now). There is no
// blur behind the window, so the QML draws it opaque, and plain Qt calls
// stand in for the KWin scripts.

#include "prism/window_effects.h"

#include <QtGui/QGuiApplication>
#include <QtGui/QIcon>
#include <QtGui/QPlatformSurfaceEvent>
#include <QtGui/QScreen>
#include <QtGui/QWindow>
#include <QtQuick/QQuickWindow>

#ifdef Q_OS_WIN
#include <windows.h>
#pragma comment(lib, "user32.lib")
#endif

namespace prism {

namespace {

#ifdef Q_OS_WIN
// Qt gives a frameless window a bare WS_POPUP style, and the taskbar only
// minimizes a window on click when it has a minimize box and a system
// menu. Neither draws anything without WS_CAPTION, so the custom frame
// stays as it is.
class TaskbarMinimize : public QObject
{
public:
    bool eventFilter(QObject *object, QEvent *event) override
    {
        if (event->type() == QEvent::PlatformSurface
            && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType()
                == QPlatformSurfaceEvent::SurfaceCreated) {
            auto *window = qobject_cast<QWindow *>(object);
            if (window && window->isTopLevel() && (window->flags() & Qt::FramelessWindowHint)) {
                const HWND hwnd = reinterpret_cast<HWND>(window->winId());
                const LONG_PTR style = GetWindowLongPtrW(hwnd, GWL_STYLE);
                SetWindowLongPtrW(hwnd, GWL_STYLE, style | WS_MINIMIZEBOX | WS_SYSMENU);
            }
        }
        return false;
    }
};
#endif

}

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
#ifdef Q_OS_WIN
    // Runs once the application exists and before any window is created.
    qApp->installEventFilter(new TaskbarMinimize);
#endif
}

}
