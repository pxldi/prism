#include "prism/window_effects.h"

#include <KWindowEffects>
#include <KWindowShadow>
#include <QtCore/QHash>
#include <QtCore/QFile>
#include <QtCore/QPointer>
#include <QtCore/QStandardPaths>
#include <QtGui/QGuiApplication>
#include <QtGui/QIcon>
#include <QtGui/QImage>
#include <QtGui/QPainter>
#include <QtGui/QPainterPath>
#include <QtGui/QRegion>
#include <QtDBus/QDBusInterface>
#include <QtDBus/QDBusReply>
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
    bool blurRequested = false;
    int blurRadius = 0;
    int shadowRadius = 0;
    bool shadowEnabled = false;
    QHash<QWindow *, QPointer<KWindowShadow>> shadows;

    void applyShadow(QWindow *window);

    // The blur follows the window's rounded corners; a plain rectangle
    // would blur the transparent corners outside the frame.
    void applyBlur(QWindow *window)
    {
        if (!enable) {
            KWindowEffects::enableBlurBehind(window, false);
            return;
        }
        QPainterPath path;
        path.addRoundedRect(QRectF(0, 0, window->width(), window->height()), blurRadius, blurRadius);
        KWindowEffects::enableBlurBehind(window, true, QRegion(path.toFillPolygon().toPolygon()));
    }

    bool eventFilter(QObject *object, QEvent *event) override
    {
        const bool created = event->type() == QEvent::PlatformSurface
            && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType()
                == QPlatformSurfaceEvent::SurfaceCreated;
        if (event->type() == QEvent::Resize && blurRequested) {
            auto *window = qobject_cast<QWindow *>(object);
            if (window && window->isExposed()) {
                applyBlur(window);
            }
        }
        if (created || event->type() == QEvent::Expose) {
            auto *window = qobject_cast<QWindow *>(object);
            if (window && window->isExposed()) {
                if (blurRequested) {
                    applyBlur(window);
                }
                if (created || !shadows.value(window)) {
                    applyShadow(window);
                }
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

// Three box blurs in a row come close to a Gaussian.
void blurAlpha(QImage &image, int radius)
{
    const int w = image.width();
    const int h = image.height();
    QList<int> line(qMax(w, h));
    for (int pass = 0; pass < 3; ++pass) {
        for (int horizontal = 0; horizontal < 2; ++horizontal) {
            const int outer = horizontal ? h : w;
            const int inner = horizontal ? w : h;
            for (int o = 0; o < outer; ++o) {
                auto px = [&](int i) -> uchar & {
                    const int x = horizontal ? i : o;
                    const int y = horizontal ? o : i;
                    return image.scanLine(y)[x * 4 + 3];
                };
                for (int i = 0; i < inner; ++i) {
                    line[i] = px(i);
                }
                int sum = 0;
                for (int i = -radius; i <= radius; ++i) {
                    sum += line[qBound(0, i, inner - 1)];
                }
                for (int i = 0; i < inner; ++i) {
                    px(i) = uchar(sum / (2 * radius + 1));
                    sum += line[qMin(i + radius + 1, inner - 1)] - line[qMax(i - radius, 0)];
                }
            }
        }
    }
}

KWindowShadowTile::Ptr tile(const QImage &source, const QRect &rect)
{
    auto t = KWindowShadowTile::Ptr::create();
    t->setImage(source.copy(rect));
    return t;
}

void BlurApplier::applyShadow(QWindow *window)
{
    if (auto old = shadows.take(window)) {
        old->destroy();
        old->deleteLater();
    }
    if (!shadowEnabled) {
        return;
    }

    // Template: the window's rounded shape, shifted down, blurred, with the
    // exact window shape cut out so the transparent corners stay clear.
    const int pad = 44;
    const int r = qMax(shadowRadius, 1);
    const int corner = pad + r;
    const int size = 2 * corner + 1;
    QImage image(size, size, QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    {
        QPainter p(&image);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(QColor(0, 0, 0, 150));
        p.drawRoundedRect(QRectF(pad, pad + 10, 2 * r + 1, 2 * r + 1), r, r);
    }
    blurAlpha(image, 10);
    {
        QPainter p(&image);
        p.setRenderHint(QPainter::Antialiasing);
        p.setCompositionMode(QPainter::CompositionMode_DestinationOut);
        p.setPen(Qt::NoPen);
        p.setBrush(Qt::black);
        p.drawRoundedRect(QRectF(pad, pad, 2 * r + 1, 2 * r + 1), r, r);
    }

    auto *shadow = new KWindowShadow(window);
    shadow->setTopLeftTile(tile(image, QRect(0, 0, corner, corner)));
    shadow->setTopTile(tile(image, QRect(corner, 0, 1, corner)));
    shadow->setTopRightTile(tile(image, QRect(corner + 1, 0, corner, corner)));
    shadow->setLeftTile(tile(image, QRect(0, corner, corner, 1)));
    shadow->setRightTile(tile(image, QRect(corner + 1, corner, corner, 1)));
    shadow->setBottomLeftTile(tile(image, QRect(0, corner + 1, corner, corner)));
    shadow->setBottomTile(tile(image, QRect(corner, corner + 1, 1, corner)));
    shadow->setBottomRightTile(tile(image, QRect(corner + 1, corner + 1, corner, corner)));
    // Tiles reach `r` px under the window; that part is hidden behind it.
    shadow->setPadding(QMargins(pad, pad, pad, pad));
    shadow->setWindow(window);
    if (shadow->create()) {
        shadows.insert(window, shadow);
    } else {
        delete shadow;
    }
}

}

void set_window_shadow(int radius, bool enable)
{
    auto *a = applier();
    a->shadowRadius = radius;
    a->shadowEnabled = enable;
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        window->removeEventFilter(a);
        window->installEventFilter(a);
        if (window->isExposed()) {
            a->applyShadow(window);
        }
    }
}

void enable_blur_behind(bool enable, int radius)
{
    applier()->enable = enable;
    applier()->blurRadius = radius;
    applier()->blurRequested = true;
    for (QWindow *window : QGuiApplication::topLevelWindows()) {
        window->removeEventFilter(applier());
        window->installEventFilter(applier());
        if (window->isExposed()) {
            applier()->applyBlur(window);
        }
    }
}

bool blur_available()
{
    if (KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind)) {
        return true;
    }
    // At startup the Wayland blur interface may not be announced yet, so
    // also ask KWin whether its Blur effect is loaded.
    QDBusInterface effects(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"),
                           QStringLiteral("org.kde.kwin.Effects"));
    const QDBusReply<bool> loaded = effects.call(QStringLiteral("isEffectLoaded"), QStringLiteral("blur"));
    return loaded.isValid() && loaded.value();
}

void use_alpha_buffer()
{
    QQuickWindow::setDefaultAlphaBuffer(true);
    // The Wayland app_id. KWin rules and Better Blur DX's class list match
    // on it, so it must not depend on the binary's file name.
    QGuiApplication::setDesktopFileName(QStringLiteral("dev.pxldi.prism"));
}

namespace {

// Runs a one-off KWin script on prism's windows.
void run_kwin_script(const QString &name, const QString &script)
{
    const QString path = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation)
                         + QStringLiteral("/%1.js").arg(name);
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return;
    }
    file.write(script.toUtf8());
    file.close();

    // A script of the same name from the last call has to go first, or
    // KWin refuses to load this one.
    QDBusInterface scripting(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"),
                             QStringLiteral("org.kde.kwin.Scripting"));
    scripting.call(QStringLiteral("unloadScript"), name);
    const QDBusReply<int> id = scripting.call(QStringLiteral("loadScript"), path, name);
    if (!id.isValid() || id.value() < 0) {
        return;
    }
    QDBusInterface run(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting/Script%1").arg(id.value()),
                       QStringLiteral("org.kde.kwin.Script"));
    run.call(QStringLiteral("run"));
}

QString quote(QString text)
{
    text.replace(QLatin1Char('\\'), QStringLiteral("\\\\")).replace(QLatin1Char('"'), QStringLiteral("\\\""));
    return text;
}

}

void keep_above(const QString &caption, bool above, bool place)
{
    run_kwin_script(QStringLiteral("prism-keep-above"),
                    QStringLiteral(
                        "for (const w of workspace.windowList()) {\n"
                        "    if (w.resourceClass !== \"dev.pxldi.prism\" || w.caption !== \"%1\") continue;\n"
                        "    w.keepAbove = %2;\n"
                        "    if (%3) {\n"
                        "        const area = workspace.clientArea(KWin.PlacementArea, w);\n"
                        "        w.frameGeometry = { x: area.x + area.width - w.width - 24,\n"
                        "                            y: area.y + area.height - w.height - 24,\n"
                        "                            width: w.width, height: w.height };\n"
                        "    }\n"
                        "}\n")
                        .arg(quote(caption), above ? QStringLiteral("true") : QStringLiteral("false"),
                             place ? QStringLiteral("true") : QStringLiteral("false")));
}

void raise_window(const QString &except)
{
    // Wayland lets a window take focus only with a token from the click
    // that asked for it, and the tray's click happens in plasmashell.
    // KWin itself may activate any window.
    run_kwin_script(QStringLiteral("prism-raise"),
                    QStringLiteral(
                        "for (const w of workspace.windowList()) {\n"
                        "    if (w.resourceClass !== \"dev.pxldi.prism\" || w.caption === \"%1\") continue;\n"
                        "    w.minimized = false;\n"
                        "    workspace.activeWindow = w;\n"
                        "}\n")
                        .arg(quote(except)));
}

void set_app_icon()
{
    // Also without an installed .desktop file, the window carries its icon.
    // A PNG icon becomes a QPixmap at once, which needs the QGuiApplication:
    // this runs after it exists, unlike use_alpha_buffer().
    QGuiApplication::setWindowIcon(QIcon(QStringLiteral(":/qt/qml/dev/pxldi/prism/icons/dev.pxldi.prism.png")));
}

}
