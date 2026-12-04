import QtQuick
import QtQuick.Effects
import QtQuick.Window
import dev.pxldi.prism

Window {
    id: window

    width: Backend.windowWidth
    height: Backend.windowHeight
    minimumWidth: 960
    minimumHeight: 600
    visible: true
    title: album ? album.name + " – prism" : "prism"
    // No KWin title bar: prism draws its own frame and window buttons.
    flags: Qt.Window | Qt.FramelessWindowHint
    // Transparent outside the rounded frame; the frame itself is opaque
    // unless `translucent` is on.
    color: "transparent"

    // Only where KWin blurs behind the window: without blur the desktop
    // would show through sharp. Checked once at startup; Settings can turn
    // it off.
    readonly property bool blurAvailable: Backend.windowBlurAvailable()
    readonly property bool translucent: blurAvailable && Backend.translucentWindow
    onTranslucentChanged: Backend.enableWindowBlur(translucent, windowRadius)

    // Changes made elsewhere (Aurral's web UI, another player, a phone) show
    // up when the window comes to the front, at most every 30 s, and every
    // 5 minutes while it stays there: the library, and Home or the liked
    // songs or playlist on screen, which keep their scroll position.
    property real lastSync: Date.now()
    function sync() {
        if (Backend.needsLogin || Backend.busy || Date.now() - lastSync < 30000)
            return;
        lastSync = Date.now();
        Backend.reloadLibrary();
        if (view === "home") {
            Backend.openHome();
        } else if (view === "page" && album && (album.kind === "liked" || album.kind === "playlist")) {
            keepScroll = page.scrollY;
            if (album.kind === "liked")
                Backend.openLiked();
            else
                Backend.openPlaylist(album.id);
        }
    }
    onActiveChanged: if (active) sync()
    Timer {
        interval: 5 * 60 * 1000
        repeat: true
        running: window.active
        onTriggered: window.sync()
    }

    // Playlists, liked albums and liked artists, newest first.
    readonly property var library: JSON.parse(Backend.libraryJson)
    readonly property var album: JSON.parse(Backend.albumJson)
    // Alt+Shift+S folds the sidebar to a strip of icons and covers. The page
    // and everything placed by it follow the width as it animates.
    property real sidebarFold: Backend.sidebarCollapsed ? 1 : 0
    Behavior on sidebarFold { NumberAnimation { duration: 340; easing.type: Easing.InOutCubic } }
    readonly property real sidebarWidth: Math.max(280, Math.min(340, width * 0.23)) * (1 - sidebarFold)
                                         + 80 * sidebarFold
    // Ctrl+Shift+L switches the layout: "classic" (bars to the edges) or
    // "floating" (islands with margins, capsule player).
    property string look: Backend.look
    readonly property bool floating: look !== "classic"
    // Ctrl+E cycles the glass edge, see GlassPanel.edge.
    property string edge: Backend.edge
    // The now-playing view takes the playing cover's colors, every other
    // view the page's.
    readonly property var nowColors: JSON.parse(Backend.nowColorsJson)
    readonly property var coverColors: JSON.parse(Backend.colorsJson)
    // Ctrl+B cycles through the backdrop styles.
    property string backdropStyle: Backend.backdropStyle
    readonly property Item panelTint: backdropStyle === "panels" ? panelMesh : null

    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    // Concentric corners: panels at the window's corners get the window's
    // radius minus the margin between them.
    // Tight corners like other current desktop apps (Claude desktop uses
    // about 12 px); the shadow and the blur region follow this value.
    readonly property int windowRadius: maximized ? 0 : 12
    readonly property int margin: floating ? 10 : Theme.gap
    readonly property real panelRadius: floating ? 12 : Theme.radius
    readonly property int playerHeight: floating ? 68 : 92
    readonly property int playerBottom: floating ? 16 : Theme.gap
    // What the main area shows: "home", "page" (album, playlist, liked,
    // artist) or "search".
    property string view: Backend.startView
    function openPage(kind, id) {
        view = "page";
        if (kind === "album")
            Backend.openAlbum(id);
        else if (kind === "playlist")
            Backend.openPlaylist(id);
        else if (kind === "artist")
            Backend.openArtist(id);
        else if (kind === "liked")
            Backend.openLiked();
        else if (kind === "genre")
            Backend.openGenre(id);
    }
    function openHome() {
        view = "home";
        Backend.openHome();
        visit({ view: "home" });
    }
    // The now-playing screen lies over everything and is not a place in
    // the history: back closes it. `nowShown` runs from 0 (the player bar)
    // to 1 (the whole window) and drives the morph between them.
    property bool nowOpen: false
    property string nowTab: "lyrics"
    property real nowShown: nowOpen ? 1 : 0
    Behavior on nowShown { NumberAnimation { duration: 520; easing.type: Easing.OutQuart } }
    function openNowPlaying(tab) {
        if (tab)
            nowTab = tab;
        if (!Backend.nowJson || Backend.nowJson === "null")
            return;
        Backend.fetchNowCover();
        nowOpen = true;
    }
    function toggleNowPlaying() {
        if (nowOpen)
            nowOpen = false;
        else
            openNowPlaying();
    }
    // The player's lyrics button: the screen on its lyrics, or closed.
    function toggleLyrics() {
        if (nowOpen && nowTab === "lyrics")
            nowOpen = false;
        else
            openNowPlaying("lyrics");
    }
    function openSettings() {
        view = "settings";
        visit({ view: "settings" });
    }
    function openSearch() {
        view = "search";
        Qt.callLater(search.focusField);
        visit({ view: "search" });
    }

    // Back and forward. Each place is { view, kind, id, scroll }. Pages are
    // recorded when their JSON arrives, so links that call Backend directly
    // (artist names, album links) count too.
    property var history: []
    property int historyIndex: -1
    // Set while back or forward loads a page, so its arrival is not a new
    // visit, and where to scroll once it is there.
    property var travel: null
    property real leftAt: 0
    // An edit reloads the page on screen (a song removed from a playlist):
    // it comes back at this scroll position instead of the top.
    property real keepScroll: -1
    // Opening this playlist starts renaming it (Rename from a menu).
    property string renameOnOpen: ""

    function scrollOf(view) {
        return view === "home" ? home.flickable.contentY
             : view === "search" ? search.flickable.contentY
             : view === "settings" ? settingsPage.flickable.contentY : page.scrollY;
    }
    function samePlace(a, b) {
        return a && b && a.view === b.view && (a.view !== "page" || (a.kind === b.kind && a.id === b.id));
    }
    // `leftAt`: the scroll of the place being left, when it is already gone
    // from the screen.
    function visit(place, leftAt) {
        if (samePlace(history[historyIndex], place))
            return;
        if (historyIndex >= 0)
            history[historyIndex].scroll = leftAt ?? scrollOf(history[historyIndex].view);
        history = history.slice(0, historyIndex + 1).concat([place]);
        historyIndex = history.length - 1;
    }
    function go(step) {
        const target = history[historyIndex + step];
        if (!target)
            return;
        history[historyIndex].scroll = scrollOf(history[historyIndex].view);
        historyIndex += step;
        if (target.view === "page") {
            travel = target;
            openPage(target.kind, target.id);
        } else {
            view = target.view;
            if (target.view === "home")
                Backend.openHome();
            const f = target.view === "home" ? home.flickable
                    : target.view === "settings" ? settingsPage.flickable : search.flickable;
            Qt.callLater(() => f.contentY = Math.min(target.scroll ?? 0, Math.max(0, f.contentHeight - f.height)));
        }
    }
    function mix(a, b, t) { return a + (b - a) * t; }
    function back() {
        if (nowOpen)
            nowOpen = false;
        else
            go(-1);
    }
    function forward() { go(1); }

    // The queue panel on the right; the page makes room for it.
    property bool queueOpen: Backend.shotQueue
    readonly property int queueWidth: 340
    property real queueShown: queueOpen ? 1 : 0
    Behavior on queueShown { NumberAnimation { duration: Theme.medium; easing.type: Easing.OutCubic } }

    Component.onCompleted: {
        if (translucent)
            Backend.enableWindowBlur(true, windowRadius);
        Backend.windowShadow(windowRadius, !maximized);
    }
    onMaximizedChanged: Backend.windowShadow(windowRadius, !maximized)
    onWindowRadiusChanged: if (translucent) Backend.enableWindowBlur(true, windowRadius)

    // Everything inside the rounded window shape.
    Item {
        id: frame
        anchors.fill: parent
        // The mesh-based backdrops and the base draw the rounded corners
        // themselves; only the photo styles need the whole window as a
        // masked layer, which costs a full extra pass per frame.
        layer.enabled: window.windowRadius > 0 && ["header", "black", "full"].includes(window.backdropStyle)
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: frameMask
        }

        // Everything the glass panels blur: backdrop plus the scrolling page.
        Item {
            id: scene
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                radius: window.windowRadius
                color: window.translucent ? "transparent" : "#09090d"
            }

            Backdrop {
                anchors.fill: parent
                cornerRadius: window.windowRadius
                style: window.backdropStyle
                translucent: window.translucent
                scroll: page.scrollY
                colors: window.coverColors
                animate: window.active
                cover: window.album?.cover ?? ""
                tint: Backend.tint
                accent: Backend.accent
            }

            AlbumPage {
                id: page
                keysEnabled: !window.nowOpen && !menu.opened && !confirm.opened && !songInfo.opened
                canGoBack: window.historyIndex > 0
                canGoForward: window.historyIndex < window.history.length - 1
                onGoBack: window.back()
                onGoForward: window.forward()
                x: window.sidebarWidth + window.margin * 2
                width: parent.width - x - (window.floating ? 0 : Theme.gap)
                       - (window.queueWidth + window.margin) * window.queueShown
                height: parent.height
                visible: window.view === "page"
                album: window.album
                accent: Backend.accent
                bottomInset: window.playerHeight + window.playerBottom + (window.floating ? 24 : 0)
                boundsBehavior: Flickable.StopAtBounds
                // SmoothScroll handles wheel and touchpad; dragging the page
                // with the mouse is not a desktop gesture anyway.
                interactive: false
                clip: true
                opacity: 0
                // Each new page slides in from slightly below.
                transform: Translate { id: slide; y: 0 }

                // Content fades out in the gaps above the top bar and below the
                // player bar, where it would otherwise show unblurred.
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: gapMask
                    // A threshold in the middle with full spread maps mask alpha
                    // to output alpha smoothly; the defaults cut hard at zero.
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }

            HomePage {
                id: home
                canGoBack: window.historyIndex > 0
                canGoForward: window.historyIndex < window.history.length - 1
                onGoBack: window.back()
                onGoForward: window.forward()
                x: page.x
                width: page.width
                height: window.height
                visible: window.view === "home"
                topInset: window.margin + 10
                bottomInset: window.playerHeight + window.playerBottom + (window.floating ? 24 : 0)
                library: window.library
                accent: Backend.accent
                onOpen: (kind, id) => window.openPage(kind, id)
            }

            SettingsPage {
                id: settingsPage
                x: page.x
                width: page.width
                height: window.height
                visible: window.view === "settings"
                topInset: window.margin + 10
                bottomInset: window.playerHeight + window.playerBottom + (window.floating ? 24 : 0)
                accent: Backend.accent
                blurAvailable: window.blurAvailable
                canGoBack: window.historyIndex > 0
                canGoForward: window.historyIndex < window.history.length - 1
                onGoBack: window.back()
                onGoForward: window.forward()
                onLogout: confirm.ask(qsTr("Log out?"),
                    qsTr("Playback stops and the login is removed from your keyring."), qsTr("Log out"),
                    () => Backend.logout())
            }

            SearchPage {
                id: search
                canGoBack: window.historyIndex > 0
                canGoForward: window.historyIndex < window.history.length - 1
                onGoBack: window.back()
                onGoForward: window.forward()
                x: page.x
                width: page.width
                height: window.height
                visible: window.view === "search"
                topInset: window.margin + 6
                bottomInset: window.playerHeight + window.playerBottom + (window.floating ? 24 : 0)
                library: window.library
                accent: Backend.accent
                onOpenArtist: id => window.openPage("artist", id)
                onOpenAlbum: id => window.openPage("album", id)
                onOpenPlaylist: id => window.openPage("playlist", id)
                onOpenGenre: name => window.openPage("genre", name)
            }
        }

        // Wheel input for the page. On its own item over the page, since a
        // handler inside the ListView would sit on its moving content.
        Item {
            x: page.x
            width: page.width
            height: page.height
            visible: window.view === "page"
            SmoothScroll { id: pageScroll; flickable: page }
        }


        // A new page appears at once, with a short fade: switching pages
        // has to feel snappy. Covers fade in by themselves when they arrive.
        Connections {
            target: Backend
            // The new model resets the list to the top before this runs, so
            // the scroll of the page being left is taken when loading starts.
            function onBusyChanged() {
                if (Backend.busy)
                    window.leftAt = window.scrollOf(window.view);
                // A reload that changed nothing sent no new page; the next
                // page must not inherit the scroll kept for it.
                else
                    Qt.callLater(() => window.keepScroll = -1);
            }
            function onAlbumJsonChanged() {
                const keep = window.keepScroll;
                window.keepScroll = -1;
                if (keep >= 0 && window.album && window.samePlace(window.history[window.historyIndex],
                        { view: "page", kind: window.album.kind, id: window.album.id })) {
                    topBar.resetForNewPage();
                    Qt.callLater(() => page.scrollTo(keep));
                    return;
                }
                if (window.album?.id === window.renameOnOpen) {
                    window.renameOnOpen = "";
                    Qt.callLater(() => page.renaming = true);
                }
                const leftAt = window.leftAt;
                window.nowOpen = false;
                window.view = "page";
                page.opacity = 0;
                topBar.resetForNewPage();
                page.scrollTo(0);
                enter.restart();
                const a = window.album;
                if (!a)
                    return;
                const place = { view: "page", kind: a.kind, id: a.id };
                const travel = window.travel;
                window.travel = null;
                if (window.samePlace(travel, place)) {
                    if (travel.scroll > 0)
                        Qt.callLater(() => page.scrollTo(travel.scroll));
                } else {
                    window.visit(place, leftAt);
                }
            }
        }
        ParallelAnimation {
            id: enter
            NumberAnimation { target: page; property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutQuad }
            NumberAnimation { target: slide; property: "y"; from: 6; to: 0; duration: 120; easing.type: Easing.OutQuad }
        }

        // Move the window by dragging the empty strip above the page;
        // double-click maximizes. Pointer handlers only take the press once it
        // turns into a drag, so the buttons under the strip keep working.
        Item {
            x: page.x + 110
            width: (settingsButton.visible ? settingsButton.x : windowButtons.x) - x - 8
            height: window.margin + 64
            DragHandler {
                target: null
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                onActiveChanged: if (active) window.startSystemMove()
            }
            TapHandler {
                onDoubleTapped: window.toggleMaximized()
            }
        }

        Sidebar {
            id: sidebar
            x: window.margin
            y: window.margin
            width: window.sidebarWidth
            fold: window.sidebarFold
            onToggleFold: Backend.collapseSidebar(!Backend.sidebarCollapsed)
            // Floating: the sidebar runs the full height, the player floats
            // over the page only.
            height: window.floating ? window.height - window.margin * 2
                                    : window.height - window.playerHeight - Theme.gap * 3
            backdrop: scene
            radius: window.panelRadius
            edge: window.edge
            coverColors: window.coverColors
            tintSource: window.panelTint
            blurSource: sharedBlur
            items: window.library
            currentId: window.album?.id ?? ""
            view: window.view !== "page" ? window.view : (page.liked ? "liked" : "page")
            accent: Backend.accent
            onItemClicked: (kind, id) => window.openPage(kind, id)
            onNavigate: target => {
                if (target === "liked")
                    window.openPage("liked", "");
                else if (target === "search")
                    window.openSearch();
                else if (target === "home")
                    window.openHome();
            }
        }

        TopBar {
            id: topBar
            sharpSource: sceneCapture
            anchors.fill: parent
            enabled: window.view === "page"
            opacity: enabled ? 1 : 0
            backdrop: scene
            tintSource: window.panelTint
            blurSource: sharedBlur
            edge: window.edge
            accent: Backend.accent
            coverColors: window.coverColors
            page: page
            albumPage: page
            title: window.album?.name ?? ""
            buttonCenterX: page.x + 32 + page.playSize / 2
            dockCenterY: window.margin + barHeight / 2
            // Ends before the settings gear left of the window buttons.
            rightEdge: Math.min((settingsButton.visible ? settingsButton.x : windowButtons.x) - 12,
                                page.x + page.width - 24)
        }

        // No login stored: the login page covers the app; the window
        // buttons stay on top of it.
        LoginPage {
            anchors.fill: parent
            visible: Backend.needsLogin
            backdrop: scene
            blurSource: sharedBlur
            edge: window.edge
            accent: Backend.accent
            coverColors: window.coverColors
        }

        IconButton {
            id: settingsButton
            opacity: 1 - window.nowShown
            x: windowButtons.x - width - 8
            y: windowButtons.y + (windowButtons.height - height) / 2
            width: 36; height: 36
            visible: !Backend.needsLogin
            icon: Icons.settings
            iconSize: 20
            active: window.view === "settings"
            activeColor: Backend.accent
            onClicked: window.view === "settings" ? window.back() : window.openSettings()
        }

        WindowButtons {
            id: windowButtons
            // Over the now-playing screen too.
            z: 2
            overStage: Math.max(0, (window.nowShown - 0.3) / 0.7)
            backdrop: scene
            blurSource: sharedBlur
            edge: window.edge
            accent: Backend.accent
            coverColors: window.coverColors
            x: window.width - width - window.margin - (window.floating ? 6 : 0)
            y: window.margin + (topBar.barHeight - height) / 2
            maximized: window.maximized
            onMinimize: window.showMinimized()
            onToggleMaximize: window.toggleMaximized()
            onClose: window.close()
        }

        PlayerBar {
            id: player
            // Fades out while the now-playing screen grows out of it.
            opacity: Math.max(0, 1 - window.nowShown / 0.25)
            enabled: !window.nowOpen
            backdrop: scene
            blurSource: sharedBlur
            sharpSource: sceneCapture
            liquid: Backend.pillGlass !== "classic"
            tintSource: window.panelTint
            edge: window.edge
            coverColors: window.coverColors
            compact: window.floating
            // Floating: a capsule centered over the page. At its widest it
            // holds every extra Settings offers next to a 140 px seek bar
            // (PlayerBar's fit: 834 px fixed, then 72 + 74 + 38 + 38).
            width: window.floating ? Math.min(page.width - 48 - window.margin, 1060) : window.width - Theme.gap * 2
            x: window.floating ? page.x + (page.width - window.margin - width) / 2 : Theme.gap
            y: window.height - height - window.playerBottom
            height: window.playerHeight
            radius: window.floating ? height / 2 : Theme.radius
            album: window.album
            accent: Backend.accent
            queueOpen: window.queueOpen
            onToggleQueue: window.queueOpen = !window.queueOpen
            lyricsOpen: window.nowOpen && window.nowTab === "lyrics"
            onToggleLyrics: window.toggleLyrics()
            onToggleNowPlaying: window.toggleNowPlaying()
            onOpenMini: window.openMini()
        }

        QueuePanel {
            backdrop: scene
            blurSource: sharedBlur
            tintSource: window.panelTint
            edge: window.edge
            accent: Backend.accent
            coverColors: window.coverColors
            radius: window.panelRadius
            width: window.queueWidth
            // Slides in from the right edge.
            x: window.width - (width + window.margin) * window.queueShown
            y: windowButtons.y + windowButtons.height + 10
            height: window.height - y - window.margin
            visible: window.queueShown > 0.001
            onClose: window.queueOpen = false
        }

        ScrollBar {
            flickable: window.view === "search" ? search.flickable : window.view === "home" ? home.flickable
                     : window.view === "settings" ? settingsPage.flickable : page
            x: page.x + page.width - width - (window.floating ? window.margin + 4 : 6)
            y: window.margin + topBar.barHeight + 8
            height: window.height - y - window.playerHeight - window.playerBottom - 16
            accent: Backend.accent
        }

        // The now-playing screen. A glass sheet grows from the player bar
        // to the whole window, tinted with the playing cover's colors; the
        // screen's contents fade in on it once it is nearly there, and the
        // cover flies from the bar to its place.
        // Under the open sheet: its anti-aliased rim at the window's edge
        // let a line of the page's colors through.
        Rectangle {
            anchors.fill: parent
            radius: window.windowRadius
            color: "#0c0d12"
            opacity: Math.max(0, (window.nowShown - 0.8) / 0.2)
            visible: opacity > 0
        }
        GlassPanel {
            id: nowSheet
            readonly property real t: window.nowShown
            visible: t > 0.001
            opacity: Math.min(1, t / 0.12)
            blocking: true
            backdrop: scene
            blurSource: sharedBlur
            edge: window.edge
            accent: Backend.nowAccent
            coverColors: window.nowColors
            fill: Qt.rgba(1, 1, 1, 0.07 * (1 - t))
            // Open, it covers the window to its edges: ending on the
            // sidebar's edge, the sidebar's rim showed through its own.
            x: window.mix(player.x, 0, t)
            y: window.mix(player.y, 0, t)
            width: window.mix(player.width, window.width, t)
            height: window.mix(player.height, window.height, t)
            radius: window.mix(player.radius, window.windowRadius, t)
            // The glass turns into a solid ground of the cover's colors as
            // it grows: the page behind must not show through the screen.
            Rectangle {
                anchors.fill: parent
                radius: nowSheet.radius
                color: "#0c0d12"
                opacity: nowSheet.t
            }
            // Two layers of the mesh: one alone lets half the dark ground
            // through, and the screen should carry the cover's colors fully.
            Repeater {
                model: 2
                MeshGradient {
                    width: nowSheet.width
                    height: nowSheet.height
                    cornerRadius: nowSheet.radius
                    colors: window.nowColors
                    fallback: Backend.tint
                    active: nowSheet.visible && window.active
                    opacity: nowSheet.t
                    swell: stage.viz.bass
                }
            }
            // Darkens the colors a little, so white text stays readable;
            // loud, bright music lifts it, so the colors pulse with it.
            // The NCS and Trap Nation rings sit on dark scenes on the
            // channels, and a ring in the song's color needs the contrast.
            Rectangle {
                anchors.fill: parent
                radius: nowSheet.radius
                property real dim: ({ ncs: 0.5, trapnation: 0.3, galaxy: 0.35 })[stage.viz.style] ?? 0.16
                Behavior on dim { NumberAnimation { duration: 400 } }
                color: Qt.rgba(0, 0, 0, (dim - 0.1 * stage.viz.level * (0.5 + stage.viz.brightness)) * nowSheet.t)
            }
        }
        NowPlayingStage {
            id: stage
            x: window.margin
            y: window.margin
            width: window.width - window.margin * 2
            height: window.height - window.margin * 2
            visible: window.nowShown > 0.01
            enabled: window.nowOpen
            opacity: Math.max(0, (window.nowShown - 0.5) / 0.5)
            transform: Translate { y: 16 * (1 - window.nowShown) }
            accent: Backend.nowAccent
            colors: window.nowColors
            live: window.nowOpen && window.visibility !== Window.Minimized
            tab: window.nowTab
            onChooseTab: tab => window.nowTab = tab
            onClose: window.nowOpen = false
        }
        Connections {
            target: Backend
            function onNowJsonChanged() {
                if (window.nowOpen)
                    Backend.fetchNowCover();
            }
        }
        RoundImage {
            id: flyingCover
            readonly property real t: window.nowShown
            visible: t > 0.001
            readonly property real size: stage.coverSize * stage.coverScale
            // It grows from the bar and pulses with the music: decode once,
            // at the stage's size.
            decodeWidth: stage.coverSize
            decodeHeight: stage.coverSize
            x: window.mix(player.x + player.inset, stage.x + stage.coverX + (stage.coverSize - size) / 2 + stage.shakeX, t)
            y: window.mix(player.y + (player.height - player.thumbSize) / 2, stage.y + stage.coverY + (stage.coverSize - size) / 2 + stage.shakeY, t)
            width: window.mix(player.thumbSize, size, t)
            height: width
            radius: window.mix(player.thumbRadius, stage.coverRadius, t)
            opacity: window.mix(1, stage.coverOpacity, t)
            source: Backend.nowCover !== "" ? Backend.nowCover : (JSON.parse(Backend.nowJson)?.cover ?? "")
            HoverHandler { enabled: window.nowOpen; cursorShape: Qt.PointingHandCursor }
            TapHandler { enabled: window.nowOpen; onTapped: window.nowOpen = false }
        }
        // Galaxy's front half, over the cover; the stage draws the back half.
        Galaxy {
            x: stage.x
            y: stage.y
            width: stage.width
            height: stage.height
            visible: stage.visible && stage.style === "galaxy"
            opacity: stage.opacity
            transform: Translate { y: 16 * (1 - window.nowShown) }
            viz: stage.viz
            front: true
        }

        // Dithering against banding in the backdrop's gradients. On top of
        // everything; it takes no input.
        ShaderEffect {
            z: 3
            anchors.fill: parent
            property size size: Qt.size(width, height)
            property real amount: 2.0
            property real radius: window.windowRadius
            fragmentShader: "qrc:/qt/qml/dev/pxldi/prism/shaders/dither.frag.qsb"
        }

        // Connection errors and the first load.
        Rectangle {
            anchors.centerIn: parent
            width: statusText.implicitWidth + 40
            height: 44
            radius: 22
            color: Qt.rgba(0, 0, 0, 0.45)
            visible: Backend.status !== ""
            Text {
                id: statusText
                anchors.centerIn: parent
                text: Backend.status
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
            }
        }
    }

    // The shared blur behind all glass panels: the scene captured once per
    // frame at half resolution and blurred once. Each panel reads its own
    // patch (shaders/glass.frag).
    ShaderEffectSource {
        id: sceneCapture
        sourceItem: scene
        width: window.width
        height: window.height
        textureSize: Qt.size(Math.ceil(window.width / 2), Math.ceil(window.height / 2))
        live: true
        visible: false
    }
    MultiEffect {
        id: sharedBlur
        width: window.width
        height: window.height
        source: sceneCapture
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1.0
        blurMax: 32
        saturation: 0.15
        visible: false
        layer.enabled: true
        layer.textureSize: Qt.size(Math.ceil(window.width / 2), Math.ceil(window.height / 2))
    }

    Rectangle {
        id: frameMask
        anchors.fill: parent
        radius: window.windowRadius
        visible: false
        layer.enabled: true
    }

    // A hairline around the frame, so the window edge reads on dark desktops.
    Rectangle {
        anchors.fill: parent
        radius: window.windowRadius
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        visible: !window.maximized
    }

    Item {
        id: gapMask
        width: page.width
        height: page.height
        visible: false
        layer.enabled: true
        Rectangle {
            width: parent.width
            // Floating: the capsule player leaves the bottom edge open, so
            // nothing needs hiding there.
            height: parent.height - (window.floating ? 0 : Theme.gap)
            gradient: Gradient {
                // Nothing shows in the gap above the top bar once it is out.
                GradientStop { position: 0.0; color: topBar.past ? "transparent" : "white" }
                GradientStop { position: window.margin / gapMask.height; color: topBar.past ? "transparent" : "white" }
                GradientStop { position: (window.margin + 30) / gapMask.height; color: "white" }
                // Scroll edge effect: in the floating layout the page fades
                // out behind the capsule player instead of ending at a bar.
                GradientStop {
                    position: window.floating ? 1 - 140 / gapMask.height : 0.999
                    color: "white"
                }
                GradientStop {
                    position: 1.0
                    color: window.floating ? Qt.rgba(1, 1, 1, 0.15) : "white"
                }
            }
        }
    }

    // The mesh the panels sample in the "panels" style. Hidden: only the
    // panels show it.
    MeshGradient {
        id: panelMesh
        width: window.width
        height: window.height
        visible: false
        colors: window.coverColors
        fallback: Backend.tint
        active: window.backdropStyle === "panels" && window.active
    }

    // Resize from the edges and corners of the frameless window.
    ResizeEdges {
        anchors.fill: parent
        enabled: !window.maximized
        onResize: edges => window.startSystemResize(edges)
    }

    function toggleMaximized() {
        if (maximized)
            showNormal();
        else
            showMaximized();
    }

    // The right-click menu, over everything. Its glass samples the scene
    // like the panels do.
    ContextMenu {
        id: menu
        anchors.fill: parent
        backdrop: scene
        blurSource: sharedBlur
        tintSource: window.panelTint
        edge: window.edge
        accent: Backend.accent
        coverColors: window.coverColors
        library: window.library
        onOpenPage: (kind, id) => window.openPage(kind, id)
        onPageEdited: window.keepScroll = page.scrollY
        onSongInfo: id => songInfo.show(id)
        onRenamePlaylist: id => {
            if (window.view === "page" && window.album?.id === id) {
                page.renaming = true;
            } else {
                window.renameOnOpen = id;
                window.openPage("playlist", id);
            }
        }
        onDeletePlaylist: item => confirm.ask(qsTr("Delete %1?").arg(item.name),
            qsTr("This deletes the playlist on your server. It cannot be undone."), qsTr("Delete"), () => {
                if (window.view === "page" && window.album?.id === item.id)
                    window.openHome();
                Backend.deletePlaylist(item.id);
            })
    }
    // A new login starts over at Home with a fresh history.
    Connections {
        target: Backend
        function onNeedsLoginChanged() {
            if (Backend.needsLogin)
                return;
            window.history = [];
            window.historyIndex = -1;
            window.openHome();
        }
    }
    ConfirmDialog {
        id: confirm
        anchors.fill: parent
        backdrop: scene
        blurSource: sharedBlur
        tintSource: window.panelTint
        edge: window.edge
        accent: Backend.accent
        coverColors: window.coverColors
    }
    SongInfoDialog {
        id: songInfo
        anchors.fill: parent
        backdrop: scene
        blurSource: sharedBlur
        tintSource: window.panelTint
        edge: window.edge
        accent: Backend.accent
        coverColors: window.coverColors
    }
    Connections {
        target: Menus
        function onRequested(kind, item, at) { menu.show(kind, item, at); }
    }

    // A desktop notification for each new song while the window is in the
    // background (or always, under PRISM_TEST_NOTIFY). It waits a moment:
    // during a change of song the player is not playing yet, a restored
    // queue stays paused, and quick skips should not each show one.
    property string notifiedId: ""
    Connections {
        target: Backend
        function onNowJsonChanged() {
            const id = JSON.parse(Backend.nowJson)?.id ?? "";
            if (id !== "" && id !== window.notifiedId)
                notifyDelay.restart();
        }
    }
    Timer {
        id: notifyDelay
        interval: 600
        onTriggered: {
            const id = JSON.parse(Backend.nowJson)?.id ?? "";
            if (id === "" || id === window.notifiedId || !Backend.playing)
                return;
            window.notifiedId = id;
            if (Backend.notifications && (!window.active || Backend.testNotify))
                Backend.notifyTrack();
        }
    }

    // The song being dragged to a playlist (SongDrag), beside the pointer.
    // Its hot spot is the pointer, so the sidebar's drop areas react to
    // where the pointer is.
    Rectangle {
        id: dragGhost
        z: 1000
        visible: SongDrag.active
        x: SongDrag.at.x + 14
        y: SongDrag.at.y + 8
        width: Math.min(320, ghostColumn.implicitWidth + 28)
        height: ghostColumn.implicitHeight + 16
        radius: 10
        color: Qt.rgba(0.11, 0.11, 0.13, 0.96)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
        Drag.active: SongDrag.active
        Drag.keys: ["prism/song"]
        Drag.hotSpot: Qt.point(-14, -8)
        Column {
            id: ghostColumn
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 292)
            Text {
                width: Math.min(implicitWidth, 292)
                text: SongDrag.song?.title ?? ""
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Text {
                width: Math.min(implicitWidth, 292)
                text: SongDrag.song?.artist ?? ""
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
        Connections {
            target: SongDrag
            function onReleased() { dragGhost.Drag.drop(); }
        }
    }

    // A short confirmation above the player ("Added to queue").
    Rectangle {
        id: toast
        property string message
        function show(text) {
            message = text;
            toastTimer.restart();
        }
        readonly property bool shown: toastTimer.running
        width: toastText.implicitWidth + 36
        height: 40
        radius: 20
        x: page.x + (page.width - window.margin - width) / 2
        y: window.height - window.playerHeight - window.playerBottom - height - 14 + (shown ? 0 : 8)
        color: "#f5f6fa"
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Behavior on y { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }
        Text {
            id: toastText
            anchors.centerIn: parent
            text: toast.message
            color: "#15161c"
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Timer { id: toastTimer; interval: 2600 }
        Connections {
            target: Backend
            function onNoticeCountChanged() { toast.show(Backend.notice); }
        }
    }

    Shortcut {
        sequence: "Space"
        onActivated: Backend.togglePause()
    }
    Shortcut {
        sequence: "Ctrl+Right"
        onActivated: Backend.next()
    }
    Shortcut {
        sequence: "Ctrl+Left"
        onActivated: Backend.previous()
    }

    // More keys, close to Spotify's; Settings lists them all.
    Shortcut {
        sequence: "Ctrl+Up"
        onActivated: Backend.setOutputVolume(Math.min(1, Backend.volume + 0.05))
    }
    Shortcut {
        sequence: "Ctrl+Down"
        onActivated: Backend.setOutputVolume(Math.max(0, Backend.volume - 0.05))
    }
    Shortcut {
        sequence: "Shift+Right"
        enabled: Backend.duration > 0
        onActivated: Backend.seek(Math.min(1, (Backend.position + 5) / Backend.duration))
    }
    Shortcut {
        sequence: "Shift+Left"
        enabled: Backend.duration > 0
        onActivated: Backend.seek(Math.max(0, (Backend.position - 5) / Backend.duration))
    }
    Shortcut {
        sequence: "Alt+Shift+B"
        onActivated: {
            const id = JSON.parse(Backend.nowJson)?.id;
            if (id)
                Backend.toggleStar(id);
        }
    }
    Shortcut {
        sequence: "Ctrl+S"
        onActivated: Backend.toggleShuffle()
    }
    Shortcut {
        sequence: "Ctrl+R"
        onActivated: Backend.cycleRepeat()
    }
    Shortcut {
        sequence: "Alt+Shift+Q"
        onActivated: window.queueOpen = !window.queueOpen
    }
    Shortcut {
        sequence: "Alt+Shift+L"
        onActivated: window.toggleLyrics()
    }
    Shortcut {
        sequence: "Ctrl+,"
        onActivated: window.view === "settings" ? window.back() : window.openSettings()
    }

    // Back and forward: the keyboard keys, Alt+arrows, and the mouse's side
    // buttons anywhere in the window.
    // StandardKey.Back is Alt+Left on Plasma; naming both would register
    // the key twice, which Qt treats as ambiguous and then ignores.
    Shortcut {
        sequences: ["Alt+Left", "Back"]
        onActivated: window.back()
    }
    Shortcut {
        sequences: ["Alt+Right", "Forward"]
        onActivated: window.forward()
    }
    Item {
        anchors.fill: parent
        TapHandler {
            acceptedButtons: Qt.BackButton | Qt.ForwardButton
            gesturePolicy: TapHandler.WithinBounds
            onTapped: (point, button) => button === Qt.BackButton ? window.back() : window.forward()
        }
    }

    Shortcut {
        sequence: "Alt+Shift+N"
        onActivated: window.toggleNowPlaying()
    }
    Shortcut {
        sequence: "Escape"
        enabled: window.nowOpen && !menu.opened && !confirm.opened && !songInfo.opened
        onActivated: window.nowOpen = false
    }
    Shortcut {
        sequence: "Ctrl+B"
        onActivated: {
            const styles = ["mesh", "soft", "panels", "header", "black", "full"];
            window.backdropStyle = styles[(styles.indexOf(window.backdropStyle) + 1) % styles.length];
        }
    }

    Shortcut {
        sequence: "Ctrl+E"
        onActivated: {
            const edges = ["plain", "grain", "prism", "aurora", "lens"];
            window.edge = edges[(edges.indexOf(window.edge) + 1) % edges.length];
        }
    }

    Shortcut {
        sequence: "Ctrl+L"
        onActivated: window.openSearch()
    }

    // The mini player takes the main window's place: the main window is
    // minimized while it shows and comes back as it was.
    MiniPlayer {
        id: mini
        colors: window.nowColors
        accent: Backend.accent
        onExpand: window.closeMini()
    }
    property bool maximizedBeforeMini: false
    function openMini() {
        if (mini.visible)
            return;
        maximizedBeforeMini = maximized;
        mini.show();
        window.showMinimized();
    }
    function closeMini() {
        if (!mini.visible)
            return;
        mini.hide();
        if (maximizedBeforeMini)
            window.showMaximized();
        else
            window.showNormal();
        window.raise();
        window.requestActivate();
    }
    Shortcut {
        sequence: "Alt+Shift+M"
        onActivated: window.openMini()
    }

    // The tray icon. A click shows the window or hides it when it is up;
    // closing hides it there too when the setting asks for that.
    property bool maximizedBeforeHide: false
    function hideMain() {
        maximizedBeforeHide = maximized;
        window.hide();
    }
    function showMain() {
        if (mini.visible)
            closeMini();
        else if (!window.visible || window.visibility === Window.Minimized)
            maximizedBeforeHide ? window.showMaximized() : window.showNormal();
        // KWin finds the window only once it is mapped again.
        raiseLater.restart();
    }
    Timer {
        id: raiseLater
        interval: 150
        onTriggered: Backend.raiseMainWindow(mini.title)
    }
    // Qt 6's quit() asks every window to close first and gives up when one
    // refuses, so a quit from the tray has to get past the hiding below.
    property bool quitting: false
    onClosing: close => {
        if (Backend.trayIcon && Backend.closeToTray && !quitting) {
            close.accepted = false;
            window.hideMain();
        }
    }
    Connections {
        target: Backend
        function onTrayAction(action) {
            if (action === "toggle")
                window.visible && window.visibility !== Window.Minimized && !mini.visible
                    ? window.hideMain() : window.showMain();
            else if (action === "show")
                window.showMain();
            else if (action === "mini")
                mini.visible ? window.closeMini() : window.openMini();
            else if (action === "quit") {
                window.quitting = true;
                Qt.quit();
            }
        }
        function onNowJsonChanged() { Backend.updateTray(); }
        function onPlayingChanged() { Backend.updateTray(); }
    }
    // PRISM_TEST_MINI: open the mini player, then minimize the main window
    // the way a user would. A KWin script can then check that the mini
    // player stays up and above.
    Timer {
        property int step: 0
        interval: 1500
        repeat: true
        running: Backend.testMini
        onTriggered: {
            switch (step++) {
            case 1: console.log("minitest open"); window.openMini(); break;
            case 2: console.log("minitest restore"); window.closeMini(); break;
            case 3: console.log("minitest reopen"); window.openMini(); break;
            case 4: console.log("minitest minimize main"); window.showMinimized(); break;
            case 9: Qt.quit(); break;
            }
        }
    }

    Shortcut {
        sequence: "Alt+Shift+S"
        onActivated: Backend.collapseSidebar(!Backend.sidebarCollapsed)
    }

    Shortcut {
        sequence: "Ctrl+Shift+L"
        onActivated: {
            const looks = ["classic", "floating"];
            Backend.setLookStyle(looks[(looks.indexOf(window.look) + 1) % looks.length]);
        }
    }

    // PRISM_TEST_SCROLL: the same pattern as the Spotify recording: one
    // notch, a pause, then five quick notches. Logs the scroll position every
    // frame, then quits.
    Timer {
        id: scrollTest
        property int tick: 0
        interval: 60
        repeat: true
        running: Backend.testScroll && !Backend.busy && page.opacity === 1
        onTriggered: {
            if (tick === 0 || (tick >= 12 && tick < 17))
                pageScroll.notch(-120);
            tick++;
            if (tick > 30) {
                stop();
                Qt.quit();
            }
        }
    }
    FrameAnimation {
        running: scrollTest.running
        onTriggered: console.log("scrolltest", (elapsedTime * 1000).toFixed(1), page.scrollY.toFixed(2))
    }

    // PRISM_TEST_PLAY: play the album from track 2, seek, pause, skip, and
    // log the player state at each step. Run with PRISM_AO=null and
    // PRISM_DRY_REPORTS=1.
    Timer {
        id: playTest
        property int step: 0
        interval: 1500
        repeat: true
        running: Backend.testPlay && !Backend.busy && page.opacity === 1
        onTriggered: {
            const s = () => console.log("playtest", step, "playing", Backend.playing,
                "index", Backend.queueIndex, "pos", Backend.position.toFixed(1),
                "dur", Backend.duration.toFixed(1), "now", JSON.parse(Backend.nowJson)?.title);
            switch (step++) {
            case 0: Backend.playAlbum(1); break;
            case 2: s(); Backend.seek(0.5); seekLog.restart(); break;
            case 3: s(); Backend.togglePause(); break;
            case 4: s(); Backend.next(); break;
            case 5: s(); Backend.togglePause(); break;
            case 6: {
                s();
                const id = JSON.parse(Backend.nowJson).id;
                Backend.toggleStar(id);
                console.log("playtest like after first toggle", JSON.parse(Backend.starChanges)[id]);
                Backend.toggleStar(id);
                console.log("playtest like after second toggle", JSON.parse(Backend.starChanges)[id]);
                break;
            }
            case 7: Qt.quit(); break;
            default: s();
            }
        }
    }

    // PRISM_FRAMELOG=1: one line per rendered frame with its duration, the
    // scroll position and the top bar's state, to find dropped frames on a
    // real screen. Keeps the window rendering every frame while on.
    FrameAnimation {
        running: Backend.frameLog
        onTriggered: console.log("frame", (elapsedTime * 1000).toFixed(1), (frameTime * 1000).toFixed(2),
            page.scrollY.toFixed(1), topBar.past ? 1 : 0, topBar.dock.toFixed(3),
            (window.screen?.refreshRate ?? 0).toFixed(1))
    }

    // PRISM_TEST_QUEUE: play from track 3, shuffle on and off, cycle repeat,
    // open the queue panel; logs queue order and the playing song.
    Timer {
        id: queueTest
        property int step: 0
        interval: 1200
        repeat: true
        running: Backend.testQueue && !Backend.busy && page.opacity === 1
        onTriggered: {
            const titles = () => JSON.parse(Backend.queueJson).map(e => e.title).slice(0, 6).join(" | ");
            const s = what => console.log("queuetest", what, "index", Backend.queueIndex,
                "now", JSON.parse(Backend.nowJson)?.title, "shuffle", Backend.shuffle,
                "repeat", Backend.repeat, "::", titles());
            switch (step++) {
            case 0: Backend.playAlbum(2); break;
            case 1: s("playing"); Backend.toggleShuffle(); break;
            case 2: s("shuffle on"); console.log("queuetest expect next", JSON.parse(Backend.queueJson)[1].title); Backend.next(); break;
            case 3: s("after next"); Backend.toggleShuffle(); break;
            case 4: s("shuffle off"); Backend.cycleRepeat(); break;
            case 5: s("repeat 1"); Backend.cycleRepeat(); break;
            case 6: s("repeat 2"); Backend.cycleRepeat(); Backend.toggleShuffle(); window.queueOpen = true; break;
            case 7: s("repeat 3, shuffle on, panel open"); break;
            case 8: if (Backend.shotPath === "") Qt.quit(); break;
            }
        }
    }

    // PRISM_SEARCH (tools/shot SEARCH=...): open the search with a query.
    Timer {
        interval: 200
        running: Backend.startSearch !== "" && !Backend.busy && page.opacity === 1
        onTriggered: {
            window.openSearch();
            search.setQuery(Backend.startSearch);
        }
    }

    // PRISM_TEST_MENU: play an album, then use the menu's actions and log
    // the queue after each (reports are dry in tests).
    Timer {
        id: menuTest
        property int step: 0
        interval: 1200
        repeat: true
        running: Backend.testMenu && !Backend.busy && page.opacity === 1
        function log(what) {
            const q = JSON.parse(Backend.queueJson);
            console.log("menutest", what, "now", JSON.parse(Backend.nowJson)?.title, "index", Backend.queueIndex, "queue",
                        q.slice(Backend.queueIndex, Backend.queueIndex + 6).map(e => e.title + (e.byHand ? "+" : "")).join(" | "));
        }
        onTriggered: {
            const tracks = window.album.tracks;
            switch (step++) {
            case 0: Backend.playAlbum(0); break;
            case 1: log("playing"); Backend.queueItem("song", tracks[5].id, false); break;
            case 2: log("queued 6th"); Backend.queueItem("song", tracks[7].id, true); break;
            case 3: log("8th next"); Backend.queueItem("song", tracks[3].id, false); break;
            case 4: log("queued 4th"); Backend.next(); break;
            case 5: log("after next"); Backend.addToPlaylist(JSON.parse(Backend.libraryJson).find(i => i.kind === "playlist").id,
                                                             "album", window.album.id); break;
            case 6: console.log("menutest notice", Backend.notice);
                    Backend.removeFromQueue(Backend.queueIndex + 2); break;
            case 7: log("removed 3rd next"); Backend.moveInQueue(Backend.queueIndex + 1, Backend.queueIndex + 3); break;
            case 8: log("moved 1st next to 3rd"); Backend.next(); break;
            case 9: log("after next"); Backend.clearQueue(); break;
            case 10: log("cleared"); Qt.quit(); break;
            }
        }
    }

    // PRISM_TEST_ARTIST: open each artist and log how long until its data
    // arrives and until the next frame is drawn.
    Timer {
        id: artistTest
        property int step: 0
        property real t0: 0
        property bool waiting: false
        readonly property var ids: Backend.testArtists.split(",").filter(x => x)
        interval: 2500
        repeat: true
        running: ids.length > 0 && !Backend.busy && page.opacity === 1 && !waiting
        onTriggered: {
            if (step >= ids.length) { Qt.quit(); return; }
            t0 = Date.now();
            waiting = true;
            Backend.openArtist(ids[step++]);
        }
    }
    Connections {
        target: Backend
        enabled: artistTest.waiting
        function onAlbumJsonChanged() {
            const data = Date.now() - artistTest.t0;
            const name = window.album?.name;
            window.frameSwapped.connect(function once() {
                window.frameSwapped.disconnect(once);
                console.log("artisttest", name, "data", data, "ms, first frame", Date.now() - artistTest.t0, "ms");
                artistTest.waiting = false;
            });
        }
    }

    // PRISM_TEST_AUTOPLAY: play an album, jump to its last song and check
    // that Autoplay appends similar songs and that they play; then start a
    // radio. Saves the queue panel as autoplay.png in the working directory.
    Timer {
        property int step: 0
        interval: 3000
        repeat: true
        running: Backend.testAutoplay && !Backend.busy && page.opacity === 1
        function log(what) {
            const q = JSON.parse(Backend.queueJson);
            console.log("autoplaytest", what, "now", JSON.parse(Backend.nowJson)?.title, "index", Backend.queueIndex,
                        "of", q.length, "autoplay", q.filter(e => e.autoplay).length,
                        "next", q.slice(Backend.queueIndex + 1, Backend.queueIndex + 4).map(e => e.title + (e.autoplay ? "*" : "")).join(" | "));
        }
        onTriggered: {
            const q = JSON.parse(Backend.queueJson);
            switch (step++) {
            case 0: Backend.playAlbum(0); window.queueOpen = true; break;
            case 1: log("album"); Backend.playQueueIndex(q.length - 1); break;
            case 2: log("at the last song"); window.contentItem.grabToImage(r => r.saveToFile("autoplay.png")); break;
            case 3: Backend.next(); break;
            case 4: log("after next"); Backend.startRadio("song", JSON.parse(Backend.nowJson).id); break;
            case 5: log("radio"); Qt.quit(); break;
            }
        }
    }

    // PRISM_TEST_SYNC: sync every 3 s, ignoring the 30 s pause, and log the
    // test playlists another instance makes.
    Timer {
        interval: 3000
        repeat: true
        running: Backend.testSync && !Backend.needsLogin
        onTriggered: {
            window.lastSync = 0;
            window.sync();
            console.log("synctest", JSON.stringify(window.library.filter(i => i.name.startsWith("prism test")).map(i => i.name)));
        }
    }

    // PRISM_TEST_PLAYLIST: create a playlist from the album on screen, open
    // it, remove its first song, rename it and delete it again. This writes
    // to the real server and leaves nothing behind.
    Timer {
        id: playlistTest
        property int step: 0
        property string id
        readonly property string name: "prism test (delete me)"
        interval: 2500
        repeat: true
        running: Backend.testPlaylist && !Backend.busy && page.opacity === 1
        function log(what) {
            const mine = window.library.filter(i => i.kind === "playlist" && i.name.startsWith("prism test"));
            console.log("playlisttest", what, "library:", JSON.stringify(mine.map(i => i.name)),
                        "page:", window.album?.name, (window.album?.tracks ?? []).length, "notice:", Backend.notice);
        }
        onTriggered: {
            switch (step++) {
            case 0: log("start"); Backend.createPlaylist(name, "album", window.album.id); break;
            case 1: {
                log("created");
                const p = window.library.find(i => i.kind === "playlist" && i.name === name);
                id = p?.id ?? "";
                window.openPage("playlist", id);
                break;
            }
            case 2: log("opened"); window.keepScroll = page.scrollY; Backend.removeFromPlaylist(id, 0); break;
            case 3: log("removed first"); Backend.renamePlaylist(id, "prism test renamed"); break;
            case 4: log("renamed"); window.openHome(); Backend.deletePlaylist(id); break;
            case 5: log("deleted"); Qt.quit(); break;
            }
        }
    }

    // PRISM_TEST_DRAG: pick the page's first three songs, drag them onto
    // your first playlist and drop them there, then queue them next. Run
    // with PRISM_DRY_REPORTS, which logs the add instead of making it. Under
    // tools/shot it holds the songs over the playlist for the shot.
    Timer {
        id: dragTest
        property int step: 0
        property var target: null
        interval: 500
        repeat: true
        running: Backend.testDrag && !Backend.busy && page.opacity === 1
        onTriggered: {
            switch (step++) {
            case 0: {
                // Three picked songs travel together.
                page.pick(0, 0);
                page.pick(2, Qt.ShiftModifier);
                const t = window.album.tracks[0];
                SongDrag.begin(page.pickedIds.length > 1
                               ? { ids: page.pickedIds, title: page.pickedIds.length + " songs", artist: "" }
                               : { id: t.id, title: t.title, artist: t.artist }, page, page.width / 2, page.height - 120);
                const p = window.library.find(i => i.kind === "playlist" && i.by === Backend.username);
                console.log("dragtest", "song", t.title, "playlist", p?.name);
                target = p ? sidebar.rowCenter(p.id) : null;
                break;
            }
            case 1: SongDrag.move(window.contentItem, target.x - 60, target.y); break;
            case 2: SongDrag.move(window.contentItem, target.x, target.y); break;
            case 6: if (Backend.shotPath === "") { SongDrag.end(); console.log("dragtest dropped"); } break;
            case 7:
                console.log("dragtest queue before", JSON.parse(Backend.queueJson).length);
                Backend.queueItem("songs", JSON.stringify(page.pickedIds), true);
                break;
            case 8: console.log("dragtest queue after", JSON.parse(Backend.queueJson).length); break;
            case 10: if (Backend.shotPath === "") Qt.quit(); break;
            }
        }
    }

    // PRISM_TEST_SWITCH: dock the top bar by scrolling, open another page,
    // log the bar's dock value per frame. It must drop at once.
    Timer {
        id: switchTest
        property int step: 0
        interval: 900
        repeat: true
        running: Backend.testSwitch && !Backend.busy && page.opacity === 1
        function log() {
            console.log("historytest", window.view, window.album?.kind, window.album?.name,
                        "scroll", Math.round(window.scrollOf(window.view)),
                        "at", window.historyIndex, "of", window.history.length, "arrows", page.canGoBack, page.canGoForward);
        }
        onTriggered: {
            switch (step++) {
            case 0: page.scrollTo(700); break;
            case 1: console.log("switchtest docked", topBar.dock.toFixed(2)); switchLog.restart(); Backend.openLiked(); break;
            // Then history: back to the album at its scroll, forward to the
            // liked songs at theirs, home, and back again.
            case 2: page.scrollTo(1500); break;
            case 3: log(); window.back(); break;
            case 4: log(); window.forward(); break;
            case 5: log(); window.openHome(); break;
            case 6: log(); window.back(); break;
            case 7: log(); Qt.quit(); break;
            }
        }
    }
    Timer { id: switchLog; interval: 500 }
    FrameAnimation {
        running: switchLog.running
        onTriggered: console.log("switchtest dock", topBar.dock.toFixed(3), "visible", topBar.visible)
    }

    // PRISM_TEST_ROWS: time creating 100 track rows (album and liked kind),
    // to find what makes a row expensive to scroll into view.
    Component { id: rowBench; TrackRow { index: 0 } }
    Timer {
        interval: 300
        running: Backend.testRows && !Backend.busy && page.opacity === 1
        onTriggered: {
            const tracks = window.album.tracks;
            for (const wide of [false, true]) {
                const made = [];
                const t0 = Date.now();
                for (let i = 0; i < 100; i++)
                    made.push(rowBench.createObject(frame, { track: tracks[i % tracks.length], wide: wide,
                        width: 900, y: -200, accent: Backend.accent }));
                const t1 = Date.now();
                console.log("rowbench wide", wide, ((t1 - t0) / 100).toFixed(3), "ms per row");
                made.forEach(o => o.destroy());
            }
            Qt.quit();
        }
    }

    // During the play test: the position every frame for 1 s after the
    // seek, to see that the bar never shows the old time again.
    Timer { id: seekLog; interval: 1000 }
    FrameAnimation {
        running: seekLog.running
        onTriggered: console.log("seeklog", Backend.position.toFixed(2))
    }

    // tools/shot: wait until loading is done, then save a frame and quit.
    Timer {
        id: shotTimer
        interval: Backend.shotDelay
        running: Backend.shotPath !== "" && !Backend.busy
        property bool started: false
        onTriggered: {
            // PLAY: start playback, seek into the song so the bar shows
            // progress, and come back once it plays.
            if (Backend.shotPlay && !started) {
                started = true;
                if (Backend.shotSong !== "")
                    Backend.playItem("song", Backend.shotSong);
                else if (window.view === "page")
                    Backend.playAlbum(2);
                else
                    Backend.togglePause();
                shotSeek.start();
                return;
            }
            // FROM: scroll there first and let things settle, then jump to
            // SCROLL, to catch a transition in the other direction.
            if (Backend.shotScrollFrom >= 0) {
                page.scrollTo(Backend.shotScrollFrom);
                shotJump.start();
                return;
            }
            if (Backend.shotMenu === "confirm") {
                confirm.ask(qsTr("Delete %1?").arg(window.album.name),
                            qsTr("This deletes the playlist on your server. It cannot be undone."), qsTr("Delete"), null);
            } else if (Backend.shotMenu === "sort") {
                page.cycleSort("title");
            } else if (Backend.shotMenu === "filter") {
                page.filterOpen = true;
                page.filter = "fred";
            } else if (Backend.shotMenu === "nowplaying") {
                window.openNowPlaying("next");
            } else if (Backend.shotMenu === "settings") {
                window.openSettings();
            } else if (Backend.shotMenu === "lyrics") {
                window.openNowPlaying("lyrics");
            } else if (Backend.shotMenu === "rename") {
                page.renaming = true;
            } else if (Backend.shotMenu === "sleep") {
                // The timer runs, so the menu shows how to turn it off.
                SleepTimer.start(30);
                Menus.open("sleep", {}, player, player.width - 180, 0);
            } else if (Backend.shotMenu === "pick") {
                // Three songs picked, their menu open.
                page.pick(0, 0);
                page.pick(2, Qt.ShiftModifier);
                Menus.open("songs", { id: JSON.stringify(page.pickedIds), count: page.pickedIds.length,
                                      liked: page.pickedLiked() }, page, 560, 560);
            } else if (Backend.shotMenu === "info") {
                // The first song's info; with PLAY it is the playing one.
                songInfo.show(window.album.tracks[0].id);
            } else if (Backend.shotMenu === "savequeue") {
                // With PLAY, which makes the save a dry report.
                Backend.createPlaylist("Queue test", "queue", "");
            } else if (Backend.shotMenu === "mini") {
                // Without minimizing the main window: a minimized window
                // stops the frames the shot waits for.
                mini.show();
            } else if (Backend.shotMenu === "playlist") {
                Menus.open("playlist", { id: window.album.id, name: window.album.name, owner: window.album.owner },
                           page, 560, 300);
            } else if (Backend.shotMenu !== "") {
                const t = window.album?.tracks?.[2];
                if (Backend.shotMenu === "album")
                    Menus.open("album", { id: window.album.id, name: window.album.name, artistId: window.album.artistId },
                               page, 560, 300);
                else
                    Menus.open("song", { id: t.id, name: t.title, artistId: t.artistId, albumId: window.album.id,
                                         starred: t.starred }, page, 520, 470);
                if (Backend.shotMenu === "sub")
                    Qt.callLater(() => { menu.subOpen = true; menu.subY = 470 + 4 * 38 + 9; });
            }
            if (Backend.shotScroll > 0 && (window.view === "home" || window.view === "settings")) {
                const f = window.view === "home" ? home.flickable : settingsPage.flickable;
                f.contentY = Math.min(Backend.shotScroll, f.contentHeight - f.height);
            }
            else if (Backend.shotScroll > 0)
                page.scrollTo(Backend.shotScroll);
            shotGrab.start();
        }
    }
    Timer {
        id: shotSeek
        interval: 1500
        onTriggered: {
            Backend.seek(0.4);
            shotTimer.restart();
        }
    }
    Timer {
        id: shotJump
        interval: 900
        onTriggered: {
            page.scrollTo(Backend.shotScroll);
            shotGrab.start();
        }
    }
    Timer {
        id: shotGrab
        interval: Backend.shotSettle
        // MENU=mini shoots the mini player's window instead.
        onTriggered: (mini.visible ? mini.contentItem : window.contentItem).grabToImage(result => {
            result.saveToFile(Backend.shotPath);
            Qt.quit();
        })
    }
}
