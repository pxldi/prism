#include "prism/window_effects.h"

#include <KWindowEffects>
#include <QtGui/QGuiApplication>
#include <QtGui/QPlatformSurfaceEvent>
#include <QtGui/QWindow>
#include <QtQuick/QQuickWindow>

namespace prism {

namespace {

// QML asks for blur before the window has a Wayland surface, and KWin drops
// a request for a surface that does not exist yet. This filter sends it again
// whenever the window is exposed, which also covers a surface recreated
// after the window was hidden.
class BlurApplier : public QObject
{
public:
    bool enable = true;

    bool eventFilter(QObject *object, QEvent *event) override
    {
        const bool created = event->type() == QEvent::PlatformSurface
            && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType()
                == QPlatformSurfaceEvent::SurfaceCreated;
        if (created || event->type() == QEvent::Expose) {
            auto *window = qobject_cast<QWindow *>(object);
            if (window && window->isExposed()) {
                KWindowEffects::enableBlurBehind(window, enable);
            }
        }
        return false;
    }
};

BlurApplier *applier()
{
    static BlurApplier *instance = new BlurApplier;
    return instance;
}

}

void enable_blur_behind(bool enable)
{
    applier()->enable = enable;
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        window->removeEventFilter(applier());
        window->installEventFilter(applier());
        if (window->isExposed()) {
            KWindowEffects::enableBlurBehind(window, enable);
        }
    }
}

void use_alpha_buffer()
{
    QQuickWindow::setDefaultAlphaBuffer(true);
    // The Wayland app_id. KWin rules and Better Blur DX's class list match
    // on it, so it must not depend on the binary's file name.
    QGuiApplication::setDesktopFileName(QStringLiteral("dev.pxldi.prism"));
}

}
