//! The one QObject QML talks to. It runs every server call on a worker thread
//! and queues the results back onto the Qt thread.

use std::pin::Pin;
use std::sync::Arc;
use std::sync::mpsc::{self, Sender};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QColor, QString};
use serde_json::json;

use crate::mpris::{Command, Mpris, Update};
use crate::playback::{Report, Session};
use crate::player::{Player, PlayerEvent};
use crate::runner::Runner;
use crate::subsonic::{Client, Song};
use crate::tray::{self, Tray};
use crate::{covers, credentials, palette, state};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qcolor.h");
        type QColor = cxx_qt_lib::QColor;
    }

    unsafe extern "C++" {
        include!("prism/window_effects.h");
        #[namespace = "prism"]
        fn enable_blur_behind(enable: bool, radius: i32);
        #[namespace = "prism"]
        fn blur_available() -> bool;
        #[namespace = "prism"]
        fn use_alpha_buffer();
        #[namespace = "prism"]
        fn set_app_icon();
        #[namespace = "prism"]
        fn set_window_shadow(radius: i32, enable: bool);
        #[namespace = "prism"]
        fn keep_above(caption: &QString, above: bool, place: bool);
        #[namespace = "prism"]
        fn raise_window(except: &QString);
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, status)]
        #[qproperty(bool, busy)]
        #[qproperty(QString, library_json)]
        #[qproperty(QString, album_json)]
        #[qproperty(QColor, accent)]
        #[qproperty(QColor, tint)]
        #[qproperty(QString, backdrop_style)]
        #[qproperty(QString, look)]
        #[qproperty(QString, edge)]
        #[qproperty(QString, colors_json)]
        #[qproperty(QString, shot_path)]
        #[qproperty(i32, shot_delay)]
        #[qproperty(i32, shot_scroll)]
        #[qproperty(i32, shot_settle)]
        #[qproperty(i32, shot_scroll_from)]
        #[qproperty(bool, test_scroll)]
        #[qproperty(bool, test_play)]
        #[qproperty(bool, frame_log)]
        #[qproperty(bool, test_rows)]
        #[qproperty(bool, test_queue)]
        #[qproperty(bool, test_switch)]
        #[qproperty(bool, test_menu)]
        #[qproperty(bool, test_playlist)]
        #[qproperty(bool, test_drag)]
        #[qproperty(bool, test_notify)]
        #[qproperty(bool, test_mini)]
        #[qproperty(bool, test_sync)]
        #[qproperty(bool, test_autoplay)]
        /// PRISM_TEST_ARTIST: artist ids to open in turn, comma-separated.
        #[qproperty(QString, test_artists)]
        /// tools/shot: open the right-click menu before the shot.
        #[qproperty(QString, shot_menu)]
        /// tools/shot: start with the queue panel open.
        #[qproperty(bool, shot_queue)]
        /// tools/shot: be playing in the shot.
        #[qproperty(bool, shot_play)]
        /// tools/shot: with PLAY, play this song instead of the page.
        #[qproperty(QString, shot_song)]
        #[qproperty(QString, start_search)]
        #[qproperty(i32, window_width)]
        #[qproperty(i32, window_height)]
        // Playback
        /// No login is stored: the window shows the login page.
        #[qproperty(bool, needs_login)]
        /// Why the last login attempt failed; empty when it did not.
        #[qproperty(QString, login_error)]
        /// The server logged in to, for the settings page.
        #[qproperty(QString, server_url)]
        /// Settings, saved in the state file: "album", "track" or "no".
        #[qproperty(QString, replaygain)]
        #[qproperty(QString, audio_device)]
        /// [{ name, description }], filled by list_audio_devices().
        #[qproperty(QString, audio_devices_json)]
        #[qproperty(bool, lrclib)]
        #[qproperty(bool, translucent_window)]
        /// Similar songs follow when the queue runs out.
        #[qproperty(bool, autoplay)]
        /// Seconds two songs overlap at a change of song; 0 is off.
        #[qproperty(f64, crossfade)]
        /// Short fades on pause, play and skip.
        #[qproperty(bool, fades)]
        /// The sidebar shows only icons and covers.
        #[qproperty(bool, sidebar_collapsed)]
        /// A desktop notification when the song changes in the background.
        #[qproperty(bool, notifications)]
        /// An icon in the system tray.
        #[qproperty(bool, tray_icon)]
        /// Closing the window hides it to the tray and playback goes on.
        #[qproperty(bool, close_to_tray)]
        /// The equalizer's ten gains in dB, as a JSON array.
        #[qproperty(QString, equalizer_json)]
        /// The now-playing visualizer: "galaxy", "trapnation", "ncs" or "off".
        #[qproperty(QString, visualizer)]
        /// The visualizer's newest frame: six bands, onset, brightness,
        /// level and 32 fine bands, comma-separated (spectrum::Frame::encode).
        #[qproperty(QString, viz_frame)]
        /// PRISM_VIZ_TRACE: the visualizer logs how old its frames are.
        #[qproperty(bool, viz_trace)]
        /// The player's glass: "liquid" (default) or "classic". Saved;
        /// PRISM_PILL overrides it for screenshots.
        #[qproperty(QString, pill_glass)]
        /// What the floating player shows when it has room (Settings, UI).
        #[qproperty(bool, pill_mini)]
        #[qproperty(bool, pill_sleep)]
        #[qproperty(bool, pill_times)]
        /// The floating player's volume: "popup" or "inline".
        #[qproperty(QString, pill_volume)]
        #[qproperty(bool, playing)]
        #[qproperty(f64, position)]
        #[qproperty(f64, duration)]
        #[qproperty(f64, volume)]
        #[qproperty(QString, now_json)]
        /// The playing cover's mesh colors and accent, for the now-playing
        /// view's backdrop.
        #[qproperty(QString, now_colors_json)]
        #[qproperty(QColor, now_accent)]
        /// { artistId, bio } for the playing song's artist, filled while
        /// the now-playing view is open.
        #[qproperty(QString, now_bio)]
        /// The playing song's 1000 px cover as a file URL, once fetched;
        /// empty until then.
        #[qproperty(QString, now_cover)]
        /// Id of the page the queue came from: an album id or "liked".
        #[qproperty(QString, queue_source)]
        #[qproperty(bool, shuffle)]
        /// "off", "all" or "one".
        #[qproperty(QString, repeat)]
        /// The queue in play order, as JSON, for the queue panel.
        #[qproperty(QString, queue_json)]
        /// Results of the last search, as JSON.
        #[qproperty(QString, search_json)]
        /// The song the info dialog shows, as JSON; "null" while it loads.
        #[qproperty(QString, song_info_json)]
        /// Album shelves for the home page, as JSON.
        #[qproperty(QString, home_json)]
        /// The genres to browse, biggest first, as JSON; "null" until loaded.
        #[qproperty(QString, genres_json)]
        /// What the window shows first: "home", or "page" when a test or
        /// tools/shot asked for a specific page.
        #[qproperty(QString, start_view)]
        #[qproperty(i32, queue_index)]
        /// Likes changed in this session, as a JSON object id -> bool. Rows
        /// prefer it over the `starred` flag they were loaded with.
        #[qproperty(QString, star_changes)]
        /// A short message for the toast ("Added to queue"). `notice_count`
        /// goes up with each one, so the same text twice shows twice.
        #[qproperty(QString, notice)]
        /// The logged-in user; only their own playlists can be edited.
        #[qproperty(QString, username)]
        /// The playing song's lyrics: { id, loading } while they are looked
        /// up, then { id, source, synced, lines: [{ ms, text }] }.
        #[qproperty(QString, lyrics_json)]
        #[qproperty(i32, notice_count)]
        /// Goes up whenever a cover arrives, so bindings that asked
        /// `cover_url` for a missing cover ask again.
        #[qproperty(i32, covers_version)]
        /// The big cover of the page on screen. Starts as the small cached
        /// cover and switches to the 1000 px one once that is there, so a
        /// page never waits for its cover.
        #[qproperty(QString, page_cover)]
        /// The version from Cargo.toml, for the About section.
        #[qproperty(QString, version)]
        type Backend = super::BackendRust;

        #[qinvokable]
        fn refresh(self: Pin<&mut Backend>);

        /// Looks up the playing song's artist's biography for the
        /// now-playing view.
        #[qinvokable]
        fn fetch_now_bio(self: Pin<&mut Backend>);

        /// Fetches the playing song's large cover for the now-playing view.
        #[qinvokable]
        fn fetch_now_cover(self: Pin<&mut Backend>);

        /// Reloads the sidebar library, without changing the page on
        /// screen; changes made in other clients show up.
        #[qinvokable]
        fn reload_library(self: Pin<&mut Backend>);

        /// Checks the login against the server and, if it works, stores it
        /// in the keyring and loads the library.
        #[qinvokable]
        fn login(self: Pin<&mut Backend>, url: &QString, username: &QString, password: &QString);

        /// Stops playback, forgets the login and shows the login page.
        #[qinvokable]
        fn logout(self: Pin<&mut Backend>);

        #[qinvokable]
        fn set_replaygain_mode(self: Pin<&mut Backend>, mode: &QString);

        #[qinvokable]
        fn set_output_device(self: Pin<&mut Backend>, name: &QString);

        /// Fills audio_devices_json with mpv's outputs.
        #[qinvokable]
        fn list_audio_devices(self: Pin<&mut Backend>);

        #[qinvokable]
        fn set_lrclib_enabled(self: Pin<&mut Backend>, enabled: bool);

        #[qinvokable]
        fn set_translucent(self: Pin<&mut Backend>, enabled: bool);

        /// "floating" or "classic".
        #[qinvokable]
        fn set_look_style(self: Pin<&mut Backend>, look: &QString);

        /// "liquid" or "classic".
        #[qinvokable]
        fn set_pill_glass_style(self: Pin<&mut Backend>, glass: &QString);

        /// Shows or hides one of the floating player's extras: "mini",
        /// "sleep" or "times".
        #[qinvokable]
        fn set_pill_item(self: Pin<&mut Backend>, item: &QString, shown: bool);

        /// "popup" or "inline".
        #[qinvokable]
        fn set_pill_volume_style(self: Pin<&mut Backend>, style: &QString);

        #[qinvokable]
        fn set_autoplay_enabled(self: Pin<&mut Backend>, enabled: bool);

        /// The sleep timer ran out: fade out over `seconds`, then pause.
        #[qinvokable]
        fn fade_to_sleep(self: Pin<&mut Backend>, seconds: f64);

        #[qinvokable]
        fn cancel_sleep(self: Pin<&mut Backend>);

        #[qinvokable]
        fn collapse_sidebar(self: Pin<&mut Backend>, collapsed: bool);

        #[qinvokable]
        fn set_notifications_enabled(self: Pin<&mut Backend>, enabled: bool);

        #[qinvokable]
        fn set_tray_enabled(self: Pin<&mut Backend>, enabled: bool);

        #[qinvokable]
        fn set_close_to_tray_enabled(self: Pin<&mut Backend>, enabled: bool);

        /// Tells the tray what is playing; Main calls it when that changes.
        #[qinvokable]
        fn update_tray(self: Pin<&mut Backend>);

        /// Brings the main window to the front over KWin; `except` is the
        /// mini player's title.
        #[qinvokable]
        fn raise_main_window(self: Pin<&mut Backend>, except: &QString);

        /// A tray click the window has to handle: "toggle", "show", "mini"
        /// or "quit". Playback clicks are handled here.
        #[qsignal]
        fn tray_action(self: Pin<&mut Backend>, action: QString);

        /// `gains`: a JSON array of ten numbers in dB.
        #[qinvokable]
        fn set_equalizer_gains(self: Pin<&mut Backend>, gains: &QString);

        /// Shows the playing song in a desktop notification, with its cover.
        #[qinvokable]
        fn notify_track(self: Pin<&mut Backend>);

        #[qinvokable]
        fn set_crossfade_seconds(self: Pin<&mut Backend>, seconds: f64);

        #[qinvokable]
        fn set_fades_enabled(self: Pin<&mut Backend>, enabled: bool);

        #[qinvokable]
        fn set_visualizer_style(self: Pin<&mut Backend>, style: &QString);

        /// Taps the playback for the visualizer while it is on screen.
        #[qinvokable]
        fn set_visualizer_active(self: Pin<&mut Backend>, active: bool);

        /// Plays a song or an artist's song followed by similar songs.
        #[qinvokable]
        fn start_radio(self: Pin<&mut Backend>, kind: &QString, id: &QString);

        #[qinvokable]
        fn open_album(self: Pin<&mut Backend>, id: &QString);

        /// Blur behind the window, inside corners of `radius` px.
        #[qinvokable]
        fn enable_window_blur(self: &Backend, enable: bool, radius: i32);

        /// Whether the window can be translucent: KWin blurs behind it and
        /// PRISM_OPAQUE is not set. Without blur the desktop would show
        /// through sharp.
        #[qinvokable]
        fn window_blur_available(self: &Backend) -> bool;

        #[qinvokable]
        fn window_shadow(self: &Backend, radius: i32, enable: bool);

        /// Keeps prism's window titled `caption` above the others (KWin).
        #[qinvokable]
        fn keep_window_above(self: &Backend, caption: &QString, above: bool, place: bool);

        /// Plays the page on screen (album or liked songs) from `index`.
        #[qinvokable]
        fn play_album(self: Pin<&mut Backend>, index: i32);

        /// Plays the page's songs in the order shown (sorted or filtered),
        /// given as their places in the page's own order, from `index`.
        #[qinvokable]
        fn play_page_order(self: Pin<&mut Backend>, positions: &QString, index: i32);

        /// Shows the liked songs, newest like first.
        #[qinvokable]
        fn open_liked(self: Pin<&mut Backend>);

        #[qinvokable]
        fn open_playlist(self: Pin<&mut Backend>, id: &QString);

        #[qinvokable]
        fn open_artist(self: Pin<&mut Backend>, id: &QString);

        /// Opens the artist called `name`, found by search. A name split
        /// off a credit ("Simon" from "Simon & Garfunkel") may not exist;
        /// then the whole `credit` is tried.
        #[qinvokable]
        fn open_artist_named(self: Pin<&mut Backend>, name: &QString, credit: &QString);

        /// Reloads the home page's shelves.
        #[qinvokable]
        fn open_home(self: Pin<&mut Backend>);

        /// Loads what the server and, for the playing song, mpv know about
        /// a song into `songInfoJson`.
        #[qinvokable]
        fn song_info(self: Pin<&mut Backend>, id: &QString);

        /// Loads the genre tiles for the search page, once per login.
        #[qinvokable]
        fn load_genres(self: Pin<&mut Backend>);

        /// Opens a genre: a random mix of its songs and its albums.
        #[qinvokable]
        fn open_genre(self: Pin<&mut Backend>, name: &QString);

        /// Searches songs, albums and artists; an empty query clears.
        #[qinvokable]
        fn search(self: Pin<&mut Backend>, query: &QString);

        /// Plays the song results from `index`.
        #[qinvokable]
        fn play_search(self: Pin<&mut Backend>, index: i32);

        #[qinvokable]
        fn toggle_pause(self: Pin<&mut Backend>);

        #[qinvokable]
        fn toggle_shuffle(self: Pin<&mut Backend>);

        /// off -> all -> one -> off
        #[qinvokable]
        fn cycle_repeat(self: Pin<&mut Backend>);

        /// Jumps to a song in the queue.
        #[qinvokable]
        fn play_queue_index(self: Pin<&mut Backend>, index: i32);

        #[qinvokable]
        fn next(self: Pin<&mut Backend>);

        #[qinvokable]
        fn previous(self: Pin<&mut Backend>);

        /// `fraction` of the current track, 0 to 1.
        #[qinvokable]
        fn seek(self: Pin<&mut Backend>, fraction: f64);

        #[qinvokable]
        fn set_output_volume(self: Pin<&mut Backend>, volume: f64);

        /// URL of a rounded cover thumbnail of `size` px if it is cached;
        /// otherwise "" and the cover is fetched in the background, after
        /// which `covers_version` changes.
        #[qinvokable]
        fn cover_url(self: Pin<&mut Backend>, id: &QString, size: i32, radius: f64) -> QString;

        /// Likes or unlikes the album or artist on screen; the library
        /// follows.
        #[qinvokable]
        fn toggle_page_star(self: Pin<&mut Backend>);

        /// Likes the song, or unlikes it if it is liked.
        #[qinvokable]
        fn toggle_star(self: Pin<&mut Backend>, id: &QString);

        /// Likes or unlikes a song, album or artist.
        #[qinvokable]
        fn set_star(self: Pin<&mut Backend>, kind: &QString, id: &QString, starred: bool);

        /// Plays a song, an album, a playlist, an artist's top songs or
        /// "liked" (the liked songs) as the new queue.
        #[qinvokable]
        fn play_item(self: Pin<&mut Backend>, kind: &QString, id: &QString);

        /// Queues the same kinds of items: right after the song playing
        /// (`next`), or after what was queued before them.
        #[qinvokable]
        fn queue_item(self: Pin<&mut Backend>, kind: &QString, id: &QString, next: bool);

        /// Appends the item's songs to a playlist on the server.
        #[qinvokable]
        fn add_to_playlist(self: Pin<&mut Backend>, playlist_id: &QString, kind: &QString, id: &QString);

        /// Creates a playlist. With an item (`kind`, `id`) it holds that
        /// item's songs; without, it is empty, named "My Playlist #N" and
        /// opens. An empty `name` picks one.
        #[qinvokable]
        fn create_playlist(self: Pin<&mut Backend>, name: &QString, kind: &QString, id: &QString);

        #[qinvokable]
        fn rename_playlist(self: Pin<&mut Backend>, id: &QString, name: &QString);

        #[qinvokable]
        fn delete_playlist(self: Pin<&mut Backend>, id: &QString);

        /// Looks up the playing song's lyrics. Called by the lyrics view
        /// only, so songs nobody reads along with are never sent to LRCLIB.
        #[qinvokable]
        fn fetch_lyrics(self: Pin<&mut Backend>);

        /// Removes the song at `index` from the queue. Only songs after the
        /// one playing can go.
        #[qinvokable]
        fn remove_from_queue(self: Pin<&mut Backend>, index: i32);

        /// Moves a coming song from `from` to `to` (both after the one
        /// playing).
        #[qinvokable]
        fn move_in_queue(self: Pin<&mut Backend>, from: i32, to: i32);

        /// Removes everything after the song playing.
        #[qinvokable]
        fn clear_queue(self: Pin<&mut Backend>);

        /// Removes the song at `index` from the playlist on screen.
        #[qinvokable]
        fn remove_from_playlist(self: Pin<&mut Backend>, id: &QString, index: i32);
    }

    impl cxx_qt::Threading for Backend {}
    impl cxx_qt::Initialize for Backend {}
}

pub struct BackendRust {
    status: QString,
    busy: bool,
    // The prototype hands lists to QML as JSON; a QAbstractListModel comes
    // once the views need incremental updates.
    library_json: QString,
    album_json: QString,
    accent: QColor,
    tint: QColor,
    backdrop_style: QString,
    look: QString,
    edge: QString,
    colors_json: QString,
    shot_path: QString,
    shot_delay: i32,
    shot_scroll: i32,
    shot_settle: i32,
    shot_scroll_from: i32,
    test_scroll: bool,
    test_play: bool,
    frame_log: bool,
    test_rows: bool,
    test_queue: bool,
    test_switch: bool,
    test_menu: bool,
    test_playlist: bool,
    test_drag: bool,
    test_notify: bool,
    test_mini: bool,
    test_sync: bool,
    test_autoplay: bool,
    test_artists: QString,
    shot_menu: QString,
    shot_queue: bool,
    shot_play: bool,
    shot_song: QString,
    start_search: QString,
    window_width: i32,
    window_height: i32,
    needs_login: bool,
    login_error: QString,
    server_url: QString,
    replaygain: QString,
    audio_device: QString,
    audio_devices_json: QString,
    lrclib: bool,
    translucent_window: bool,
    autoplay: bool,
    crossfade: f64,
    fades: bool,
    sidebar_collapsed: bool,
    notifications: bool,
    tray_icon: bool,
    close_to_tray: bool,
    equalizer_json: QString,
    visualizer: QString,
    viz_frame: QString,
    viz_trace: bool,
    /// Started the first time the visualizer shows.
    capture: Option<crate::capture::Capture>,
    /// Autoplay is fetching songs; it asks once at a time.
    autoplay_pending: bool,
    /// Songs played lately, newest last, so Autoplay does not repeat them.
    played: std::collections::VecDeque<String>,
    pill_glass: QString,
    pill_mini: bool,
    pill_sleep: bool,
    pill_times: bool,
    pill_volume: QString,
    playing: bool,
    position: f64,
    duration: f64,
    volume: f64,
    now_json: QString,
    now_colors_json: QString,
    now_accent: QColor,
    now_bio: QString,
    now_cover: QString,
    queue_source: QString,
    shuffle: bool,
    repeat: QString,
    queue_json: QString,
    search_json: QString,
    home_json: QString,
    song_info_json: QString,
    genres_json: QString,
    start_view: QString,
    /// The query results are wanted for; older answers are dropped.
    search_query: String,
    search_songs: Vec<QueueEntry>,
    /// The queue in its page's order; `queue` is the play order.
    natural: Vec<QueueEntry>,
    /// For each place in `queue`, its index in `natural`.
    order: Vec<usize>,
    /// While mpv's playlist is rebuilt for shuffle, it reports passing
    /// indices that do not match the new queue yet; only this one counts.
    reorder_target: Option<i64>,
    queue_index: i32,
    /// Songs queued by hand that wait right after the current one; "Add to
    /// queue" goes behind them, like Spotify's "Next in queue".
    queued_ahead: usize,
    star_changes: QString,
    notice: QString,
    notice_count: i32,
    username: QString,
    lyrics_json: QString,
    covers_version: i32,
    page_cover: QString,
    version: QString,
    /// Covers being fetched, so a row asking twice does not fetch twice.
    covers_pending: std::collections::HashSet<String>,
    /// The likes behind `star_changes`.
    stars: std::collections::HashMap<String, bool>,
    client: Option<Arc<Client>>,
    /// The page on screen, kept so its play button can queue it.
    shown: Option<Shown>,
    queue: Vec<QueueEntry>,
    player: Option<Player>,
    session: Session,
    reports: Option<Sender<Report>>,
    /// mpv's pause flag; `playing` also needs a current track.
    paused: bool,
    mpris: Option<Mpris>,
    tray: Option<Tray>,
    runner: Option<Runner>,
    /// Where the last seek went and when. Until mpv reports a position near
    /// it, older positions from the poll are dropped, or the bar would jump
    /// back to the old time for a moment.
    seek_target: Option<(f64, std::time::Instant)>,
    /// Where the restored song continues, applied once mpv has loaded it.
    pending_seek: Option<f64>,
}

enum Page {
    Liked,
    Playlist(String),
    Artist(String),
    Genre(String),
}

/// A list of songs on screen: an album or the liked songs.
struct Shown {
    id: String,
    /// The page's own cover (album or playlist art).
    cover_id: Option<String>,
    entries: Vec<QueueEntry>,
}

#[derive(Clone)]
struct QueueEntry {
    song: Song,
    album_id: String,
    album_name: String,
    cover: Option<String>,
    /// Added by Autoplay when the queue ran out, not chosen by hand.
    autoplay: bool,
    /// Queued by hand (Play next, Add to queue): shown as "Next in queue".
    by_hand: bool,
}

impl Default for BackendRust {
    fn default() -> Self {
        let p = palette::Palette::default();
        let saved = state::load();
        Self {
            status: QString::from("Starting"),
            busy: false,
            library_json: QString::from("[]"),
            album_json: QString::from("null"),
            accent: rgb(p.accent),
            tint: rgb(p.tint),
            backdrop_style: QString::from(&std::env::var("PRISM_BACKDROP").unwrap_or_else(|_| "mesh".into())),
            colors_json: QString::from(&colors_json(&p)),
            look: QString::from(&std::env::var("PRISM_LOOK").unwrap_or_else(|_| saved.look.clone())),
            edge: QString::from(&std::env::var("PRISM_EDGE").unwrap_or_else(|_| "aurora".into())),
            shot_path: QString::default(),
            shot_delay: 0,
            shot_scroll: 0,
            shot_settle: 400,
            shot_scroll_from: -1,
            test_scroll: std::env::var_os("PRISM_TEST_SCROLL").is_some(),
            test_play: std::env::var_os("PRISM_TEST_PLAY").is_some(),
            frame_log: std::env::var_os("PRISM_FRAMELOG").is_some(),
            test_rows: std::env::var_os("PRISM_TEST_ROWS").is_some(),
            test_queue: std::env::var_os("PRISM_TEST_QUEUE").is_some(),
            test_switch: std::env::var_os("PRISM_TEST_SWITCH").is_some(),
            test_menu: std::env::var_os("PRISM_TEST_MENU").is_some(),
            test_playlist: std::env::var_os("PRISM_TEST_PLAYLIST").is_some(),
            test_drag: std::env::var_os("PRISM_TEST_DRAG").is_some(),
            test_notify: std::env::var_os("PRISM_TEST_NOTIFY").is_some(),
            test_mini: std::env::var_os("PRISM_TEST_MINI").is_some(),
            test_sync: std::env::var_os("PRISM_TEST_SYNC").is_some(),
            test_autoplay: std::env::var_os("PRISM_TEST_AUTOPLAY").is_some(),
            test_artists: QString::from(&std::env::var("PRISM_TEST_ARTIST").unwrap_or_default()),
            shot_menu: QString::from(&std::env::var("PRISM_MENU").unwrap_or_default()),
            shot_queue: std::env::var_os("PRISM_QUEUE").is_some_and(|s| !s.is_empty()),
            shot_play: std::env::var_os("PRISM_PLAY").is_some_and(|s| !s.is_empty()),
            shot_song: QString::from(&std::env::var("PRISM_SONG").unwrap_or_default()),
            start_search: QString::from(&std::env::var("PRISM_SEARCH").unwrap_or_default()),
            window_width: 1440,
            window_height: 900,
            needs_login: false,
            login_error: QString::default(),
            server_url: QString::default(),
            replaygain: QString::from(&saved.replaygain),
            audio_device: QString::from(&saved.audio_device),
            audio_devices_json: QString::from("[]"),
            lrclib: saved.lrclib,
            translucent_window: saved.translucent,
            autoplay: saved.autoplay,
            crossfade: saved.crossfade,
            fades: saved.fades,
            notifications: saved.notifications,
            tray_icon: saved.tray,
            close_to_tray: saved.close_to_tray,
            equalizer_json: QString::from(&serde_json::to_string(&eq_gains(&saved.equalizer)).unwrap_or_default()),
            // PRISM_SIDEBAR=collapsed lets tools/shot show the narrow sidebar.
            sidebar_collapsed: match std::env::var("PRISM_SIDEBAR") {
                Ok(v) => v == "collapsed",
                Err(_) => saved.sidebar_collapsed,
            },
            visualizer: QString::from(&saved.visualizer),
            viz_frame: QString::default(),
            viz_trace: std::env::var_os("PRISM_VIZ_TRACE").is_some(),
            capture: None,
            autoplay_pending: false,
            played: std::collections::VecDeque::new(),
            pill_glass: QString::from(&std::env::var("PRISM_PILL").unwrap_or_else(|_| saved.pill_glass.clone())),
            pill_mini: saved.pill_mini,
            pill_sleep: saved.pill_sleep,
            pill_times: saved.pill_times,
            pill_volume: QString::from(&saved.pill_volume),
            playing: false,
            position: 0.0,
            duration: 0.0,
            volume: saved.volume,
            now_json: QString::from("null"),
            now_colors_json: QString::from("[]"),
            now_accent: rgb(p.accent),
            now_bio: QString::from("null"),
            now_cover: QString::default(),
            queue_source: QString::default(),
            shuffle: saved.shuffle,
            repeat: QString::from(&saved.repeat),
            queue_json: QString::from("[]"),
            search_json: QString::from("null"),
            home_json: QString::from("null"),
            song_info_json: QString::from("null"),
            genres_json: QString::from("null"),
            start_view: QString::from(if std::env::var("PRISM_START").is_ok_and(|s| s == "home") {
                "home"
            } else if std::env::var("PRISM_START").is_ok_and(|s| s == "settings") {
                "settings"
            } else if std::env::var_os("PRISM_ALBUM").is_some()
                || std::env::var_os("PRISM_START").is_some_and(|s| !s.is_empty())
            {
                "page"
            } else {
                "home"
            }),
            search_query: String::new(),
            search_songs: Vec::new(),
            natural: Vec::new(),
            order: Vec::new(),
            reorder_target: None,
            queue_index: -1,
            queued_ahead: 0,
            star_changes: QString::from("{}"),
            notice: QString::default(),
            notice_count: 0,
            username: QString::default(),
            lyrics_json: QString::from("null"),
            covers_version: 0,
            page_cover: QString::default(),
            version: QString::from(env!("CARGO_PKG_VERSION")),
            covers_pending: std::collections::HashSet::new(),
            stars: std::collections::HashMap::new(),
            client: None,
            shown: None,
            queue: Vec::new(),
            player: None,
            session: Session::default(),
            reports: None,
            paused: false,
            mpris: None,
            tray: None,
            runner: None,
            seek_target: None,
            pending_seek: None,
        }
    }
}

fn colors_json(p: &palette::Palette) -> String {
    let hex: Vec<String> = p
        .colors
        .iter()
        .map(|c| format!("#{:02x}{:02x}{:02x}", c[0], c[1], c[2]))
        .collect();
    serde_json::to_string(&hex).unwrap_or_default()
}

fn rgb(c: [u8; 3]) -> QColor {
    QColor::from_rgb(c[0] as i32, c[1] as i32, c[2] as i32)
}

impl cxx_qt::Initialize for qobject::Backend {
    fn initialize(mut self: Pin<&mut Self>) {
        // tools/shot drives these, so screenshots come out at a fixed size.
        if let Ok(path) = std::env::var("PRISM_SHOT") {
            self.as_mut().set_shot_path(QString::from(&path));
            if let Ok(style) = std::env::var("PRISM_VIZ") {
                self.as_mut().set_visualizer(QString::from(&style));
            }
            let delay = std::env::var("PRISM_SHOT_DELAY").ok().and_then(|d| d.parse().ok());
            self.as_mut().set_shot_delay(delay.unwrap_or(4000));
            let scroll = std::env::var("PRISM_SHOT_SCROLL").ok().and_then(|d| d.parse().ok());
            self.as_mut().set_shot_scroll(scroll.unwrap_or(0));
            if let Some(from) = std::env::var("PRISM_SHOT_FROM").ok().and_then(|d| d.parse().ok()) {
                self.as_mut().set_shot_scroll_from(from);
            }
            if let Some(settle) = std::env::var("PRISM_SHOT_SETTLE").ok().and_then(|d| d.parse().ok()) {
                self.as_mut().set_shot_settle(settle);
            }
        }
        if let Some((w, h)) = std::env::var("PRISM_SIZE").ok().and_then(|s| {
            let (w, h) = s.split_once('x')?;
            Some((w.parse().ok()?, h.parse().ok()?))
        }) {
            self.as_mut().set_window_width(w);
            self.as_mut().set_window_height(h);
        }
        if self.tray_icon {
            self.as_mut().start_tray();
        }
        // KRunner's search; tests and screenshots leave the name to the
        // running app.
        if std::env::var_os("PRISM_SHOT").is_none() {
            let qt = self.qt_thread();
            let runner = Runner::spawn(move |r| {
                qt.queue(move |this| {
                    let (kind, id) = (QString::from(&r.kind), QString::from(&r.id));
                    match r.action.as_str() {
                        "next" => this.queue_item(&kind, &id, true),
                        "queue" => this.queue_item(&kind, &id, false),
                        _ => this.play_item(&kind, &id),
                    }
                })
                .ok();
            });
            self.as_mut().rust_mut().runner = Some(runner);
        }
        self.refresh();
    }
}

impl qobject::Backend {
    fn refresh(mut self: Pin<&mut Self>) {
        // No login yet: the login page, not an error.
        // PRISM_LOGIN_PAGE shows it with a login stored, for screenshots.
        if std::env::var_os("PRISM_LOGIN_PAGE").is_some() || matches!(credentials::load(), Ok(None)) {
            self.as_mut().set_status(QString::default());
            self.as_mut().set_busy(false);
            self.as_mut().set_needs_login(true);
            return;
        }
        self.as_mut().set_needs_login(false);
        self.as_mut().set_busy(true);
        self.as_mut().set_status(QString::from("Connecting"));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = load_library();
            qt.queue(move |mut this| match result {
                Ok((client, library, first, _)) => {
                    let reports = spawn_reporter(client.clone());
                    this.as_mut().rust_mut().reports = Some(reports);
                    this.as_mut().set_username(QString::from(client.username()));
                    this.as_mut().set_server_url(QString::from(client.server_url()));
                    if let Some(runner) = this.runner.as_ref() {
                        runner.set_client(Some(client.clone()));
                    }
                    this.as_mut().rust_mut().client = Some(client);
                    this.as_mut().restore_queue();
                    this.as_mut().set_library_json(QString::from(&library));
                    this.as_mut().set_status(QString::from(""));
                    // tools/shot: START=liked or START=playlist opens that first.
                    let start = std::env::var("PRISM_START").unwrap_or_default();
                    let first_playlist = serde_json::from_str::<serde_json::Value>(&library).ok().and_then(|v| {
                        v.as_array()?
                            .iter()
                            .find(|i| i["kind"] == "playlist")
                            .and_then(|i| i["id"].as_str().map(str::to_string))
                    });
                    let first_artist = serde_json::from_str::<serde_json::Value>(&library).ok().and_then(|v| {
                        v.as_array()?
                            .iter()
                            .find(|i| i["kind"] == "artist")
                            .and_then(|i| i["id"].as_str().map(str::to_string))
                    });
                    // Home and Settings need no page loaded behind them.
                    let home = matches!(this.start_view.to_string().as_str(), "home" | "settings");
                    // Home loads in any case: it is also there when the
                    // window starts on another page.
                    this.as_mut().open_home();
                    if home {
                        this.as_mut().set_busy(false);
                    } else if start == "liked" {
                        this.open_liked();
                    } else if let (true, Some(id)) = (start == "playlist", first_playlist) {
                        this.open_playlist(&QString::from(&id));
                    } else if let (true, Some(id)) = (start == "artist", first_artist) {
                        this.open_artist(&QString::from(&id));
                    } else if let Some(name) = start.strip_prefix("genre:") {
                        this.open_genre(&QString::from(name));
                    } else if let Some(id) = first {
                        this.open_album(&QString::from(&id));
                    } else {
                        this.set_busy(false);
                    }
                }
                Err(e) => {
                    this.as_mut().set_status(QString::from(&e));
                    this.set_busy(false);
                }
            })
            .ok();
        });
    }

    fn open_album(mut self: Pin<&mut Self>, id: &QString) {
        let Some(client) = self.client.clone() else { return };
        self.as_mut().set_busy(true);
        let id = id.to_string();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = load_album(&client, &id);
            qt.queue(move |mut this| {
                match result {
                    Ok((json, pal, shown)) => {
                        this.as_mut().rust_mut().shown = Some(shown);
                        this.as_mut().show_page_cover();
                        this.as_mut().set_accent(rgb(pal.accent));
                        this.as_mut().set_tint(rgb(pal.tint));
                        this.as_mut().set_colors_json(QString::from(&colors_json(&pal)));
                        this.as_mut().set_album_json(QString::from(&json));
                    }
                    Err(e) => this.as_mut().set_status(QString::from(&e)),
                }
                this.set_busy(false);
            })
            .ok();
        });
    }

    fn open_liked(self: Pin<&mut Self>) {
        self.open_page(Page::Liked);
    }

    fn open_playlist(self: Pin<&mut Self>, id: &QString) {
        self.open_page(Page::Playlist(id.to_string()));
    }

    fn open_artist_named(self: Pin<&mut Self>, name: &QString, credit: &QString) {
        let Some(client) = self.client.clone() else { return };
        let (name, credit) = (
            name.to_string().trim().to_string(),
            credit.to_string().trim().to_string(),
        );
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let find = |wanted: &str| {
                client
                    .search(wanted)
                    .ok()?
                    .artists
                    .into_iter()
                    .find(|a| a.name.trim().eq_ignore_ascii_case(wanted))
                    .map(|a| a.id)
            };
            let found = find(&name).or_else(|| if credit != name { find(&credit) } else { None });
            qt.queue(move |mut this| match found {
                Some(id) => this.open_artist(&QString::from(&id)),
                None => this.as_mut().notify(&format!("No artist page for {name}")),
            })
            .ok();
        });
    }

    fn open_artist(self: Pin<&mut Self>, id: &QString) {
        self.open_page(Page::Artist(id.to_string()));
    }

    fn open_genre(self: Pin<&mut Self>, name: &QString) {
        self.open_page(Page::Genre(name.to_string()));
    }

    fn song_info(mut self: Pin<&mut Self>, id: &QString) {
        self.as_mut().set_song_info_json(QString::from("null"));
        let Some(client) = self.client.clone() else { return };
        let id = id.to_string();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = client.raw("getSong", &[("id", &id)]);
            qt.queue(move |mut this| {
                let mut song = match result {
                    Ok(v) => v.get("song").cloned().unwrap_or_default(),
                    Err(e) => return this.as_mut().notify(&e),
                };
                let playing = this.session.current_id().is_some_and(|c| c == id);
                if let (true, Some(player)) = (playing, this.player.as_ref()) {
                    song["stream"] = player.stream_info();
                }
                this.as_mut().set_song_info_json(QString::from(&song.to_string()));
            })
            .ok();
        });
    }

    fn load_genres(self: Pin<&mut Self>) {
        if self.genres_json.to_string() != "null" {
            return;
        }
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = load_genres(&client);
            qt.queue(move |mut this| match result {
                Ok(json) => this.as_mut().set_genres_json(QString::from(&json)),
                Err(e) => this.as_mut().set_status(QString::from(&e)),
            })
            .ok();
        });
    }

    /// Loads a page of songs on a worker thread.
    fn open_page(mut self: Pin<&mut Self>, page: Page) {
        let Some(client) = self.client.clone() else { return };
        self.as_mut().set_busy(true);
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = match &page {
                Page::Playlist(id) => load_playlist(&client, id),
                Page::Artist(id) => load_artist(&client, id),
                Page::Liked => load_liked(&client),
                Page::Genre(name) => load_genre(&client, name),
            };
            qt.queue(move |mut this| {
                match result {
                    Ok((json, pal, shown)) => {
                        // An artist whose picture is not cached yet keeps the
                        // current colors until the picture is there.
                        let later = match &page {
                            Page::Artist(_) => shown.cover_id.clone().filter(|c| !covers::path(c, 128).exists()),
                            _ => None,
                        };
                        let page_id = shown.id.clone();
                        this.as_mut().rust_mut().shown = Some(shown);
                        this.as_mut().show_page_cover();
                        if later.is_none() {
                            this.as_mut().set_accent(rgb(pal.accent));
                            this.as_mut().set_tint(rgb(pal.tint));
                            this.as_mut().set_colors_json(QString::from(&colors_json(&pal)));
                        }
                        this.as_mut().set_album_json(QString::from(&json));
                        if let Some(cover) = later {
                            this.as_mut().apply_palette_later(page_id, cover);
                        }
                    }
                    Err(e) => this.as_mut().set_status(QString::from(&e)),
                }
                this.set_busy(false);
            })
            .ok();
        });
    }

    fn window_blur_available(&self) -> bool {
        std::env::var_os("PRISM_OPAQUE").is_none_or(|v| v.is_empty()) && qobject::blur_available()
    }

    fn enable_window_blur(&self, enable: bool, radius: i32) {
        qobject::enable_blur_behind(enable, radius);
    }

    fn window_shadow(&self, radius: i32, enable: bool) {
        qobject::set_window_shadow(radius, enable);
    }

    fn keep_window_above(&self, caption: &QString, above: bool, place: bool) {
        qobject::keep_above(caption, above, place);
    }

    fn play_page_order(self: Pin<&mut Self>, positions: &QString, index: i32) {
        let Some(shown) = self.shown.as_ref() else { return };
        let order: Vec<usize> = serde_json::from_str(&positions.to_string()).unwrap_or_default();
        let entries: Vec<QueueEntry> = order.iter().filter_map(|&i| shown.entries.get(i).cloned()).collect();
        let source = shown.id.clone();
        self.play_entries(entries, index, source, None);
    }

    fn play_album(self: Pin<&mut Self>, index: i32) {
        let Some(shown) = self.shown.as_ref() else { return };
        let (queue, source) = (shown.entries.clone(), shown.id.clone());
        self.play_entries(queue, index, source, None);
    }

    fn open_home(self: Pin<&mut Self>) {
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let json = load_home(&client);
            qt.queue(move |mut this| this.as_mut().set_home_json(QString::from(&json)))
                .ok();
        });
    }

    fn play_search(self: Pin<&mut Self>, index: i32) {
        let queue = self.search_songs.clone();
        self.play_entries(queue, index, "search".to_string(), None);
    }

    fn search(mut self: Pin<&mut Self>, query: &QString) {
        let query = query.to_string().trim().to_string();
        self.as_mut().rust_mut().search_query = query.clone();
        if query.is_empty() {
            self.as_mut().rust_mut().search_songs.clear();
            self.as_mut().set_search_json(QString::from("null"));
            return;
        }
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = client.search(&query);
            qt.queue(move |mut this| {
                // Typing on started newer searches; only the last one counts.
                if this.search_query != query {
                    return;
                }
                match result {
                    Ok(found) => {
                        let (json, songs) = search_page(&query, found);
                        this.as_mut().rust_mut().search_songs = songs;
                        this.as_mut().set_search_json(QString::from(&json));
                    }
                    Err(e) => this.as_mut().set_status(QString::from(&e)),
                }
            })
            .ok();
        });
    }

    /// Replaces the queue and plays from `index`. With `resume`, the queue
    /// is the one restored at startup: it keeps its order and waits paused
    /// at that many seconds.
    fn play_entries(mut self: Pin<&mut Self>, queue: Vec<QueueEntry>, index: i32, source: String, resume: Option<f64>) {
        let Some(client) = self.client.clone() else { return };
        if queue.is_empty() {
            return;
        }
        let start = (index.max(0) as usize).min(queue.len() - 1);
        // With shuffle on, the chosen song plays first and the rest follow
        // in random order.
        let order: Vec<usize> = if self.shuffle && resume.is_none() {
            let mut rest: Vec<usize> = (0..queue.len()).filter(|i| *i != start).collect();
            shuffle_in_place(&mut rest);
            std::iter::once(start).chain(rest).collect()
        } else {
            (0..queue.len()).collect()
        };
        let first = if self.shuffle && resume.is_none() { 0 } else { start };
        let natural = queue;
        let queue: Vec<QueueEntry> = order.iter().map(|&i| natural[i].clone()).collect();
        let urls: Vec<String> = queue.iter().map(|e| client.stream_url(&e.song.id)).collect();
        if self.player.is_none() {
            let device = self.as_mut().mpv_device();
            match Player::new(resume.is_some(), &self.replaygain.to_string(), &device) {
                Ok(player) => {
                    let qt = self.qt_thread();
                    player.spawn_events(move |event| {
                        qt.queue(move |this| this.on_player_event(event)).ok();
                    });
                    player.set_volume(self.volume);
                    player.set_repeat(&self.repeat.to_string());
                    player.set_crossfade(self.crossfade);
                    player.set_fades(self.fades);
                    player.set_equalizer(&self.equalizer());
                    self.as_mut().rust_mut().player = Some(player);
                    let qt = self.qt_thread();
                    let mpris = Mpris::spawn(move |command| {
                        qt.queue(move |this| this.on_mpris_command(command)).ok();
                    });
                    mpris.send(Update::Volume(self.volume));
                    mpris.send(Update::Shuffle(self.shuffle));
                    mpris.send(Update::Repeat(self.repeat.to_string()));
                    self.as_mut().rust_mut().mpris = Some(mpris);
                }
                Err(e) => {
                    self.as_mut().set_status(QString::from(&e));
                    return;
                }
            }
        }

        let ids = queue.iter().map(|e| e.song.id.clone()).collect();
        let mut rust = self.as_mut().rust_mut();
        rust.session.set_queue(ids);
        rust.queue = queue;
        rust.natural = natural;
        rust.order = order;
        // mpv passes other indices on the way to `first`; only `first`
        // is the song that plays.
        rust.reorder_target = Some(first as i64);
        rust.queued_ahead = 0;
        rust.pending_seek = resume.filter(|p| *p > 0.5);
        if resume.is_some() {
            rust.paused = true;
            rust.session.on_paused(true);
        }
        if let Some(player) = rust.player.as_ref()
            && let Err(e) = player.load(&urls, first, resume.is_some())
        {
            self.as_mut().set_status(QString::from(&e));
            return;
        }
        // mpv reports a position only when it differs from the last one it
        // reported; a new queue starting where the old one stood (both at 0)
        // sends nothing, and the old song would stay on screen. So the start
        // is applied here; mpv's own report of it later changes nothing.
        self.as_mut().on_player_event(PlayerEvent::Index(first as i64));
        self.as_mut().set_queue_source(QString::from(&source));
        self.as_mut().publish_queue();
        self.save_state();
    }

    fn save_state(&self) {
        state::State {
            volume: self.volume,
            shuffle: self.shuffle,
            repeat: self.repeat.to_string(),
            source: self.queue_source.to_string(),
            replaygain: self.replaygain.to_string(),
            audio_device: self.audio_device.to_string(),
            lrclib: self.lrclib,
            autoplay: self.autoplay,
            crossfade: self.crossfade,
            fades: self.fades,
            notifications: self.notifications,
            tray: self.tray_icon,
            close_to_tray: self.close_to_tray,
            equalizer: self.equalizer(),
            sidebar_collapsed: match std::env::var_os("PRISM_SIDEBAR") {
                Some(_) => state::load().sidebar_collapsed,
                None => self.sidebar_collapsed,
            },
            // A screenshot's style (PRISM_VIZ) is not the owner's choice.
            visualizer: match std::env::var_os("PRISM_VIZ") {
                Some(_) => state::load().visualizer,
                None => self.visualizer.to_string(),
            },
            translucent: self.translucent_window,
            // Likewise a layout or glass forced by PRISM_LOOK or PRISM_PILL.
            look: match std::env::var_os("PRISM_LOOK") {
                Some(_) => state::load().look,
                None => self.look.to_string(),
            },
            pill_glass: match std::env::var_os("PRISM_PILL") {
                Some(_) => state::load().pill_glass,
                None => self.pill_glass.to_string(),
            },
            pill_mini: self.pill_mini,
            pill_sleep: self.pill_sleep,
            pill_times: self.pill_times,
            pill_volume: self.pill_volume.to_string(),
        }
        .save();
    }

    /// Loads the queue the server saved last time, paused where it stopped,
    /// unless something already plays.
    fn restore_queue(self: Pin<&mut Self>) {
        // The play test starts its own queue.
        if self.test_play {
            return;
        }
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let saved = match client.play_queue() {
                Ok(Some(q)) if !q.entry.is_empty() => q,
                Ok(_) => return,
                Err(e) => {
                    eprintln!("prism: restore queue: {e}");
                    return;
                }
            };
            qt.queue(move |this| {
                if this.player.is_some() {
                    return;
                }
                let index = saved
                    .current
                    .as_ref()
                    .and_then(|c| saved.entry.iter().position(|s| &s.id == c))
                    .unwrap_or(0);
                let queue = saved.entry.into_iter().map(entry_for).collect();
                let source = state::load().source;
                this.play_entries(queue, index as i32, source, Some(saved.position as f64 / 1000.0));
            })
            .ok();
        });
    }

    fn publish_queue(mut self: Pin<&mut Self>) {
        let list: Vec<_> = self
            .queue
            .iter()
            .map(|e| {
                json!({
                    "id": e.song.id, "title": e.song.title, "artist": e.song.artist,
                    "coverId": e.song.cover_art, "duration": e.song.duration,
                    "artistId": e.song.artist_id, "albumId": e.album_id,
                    "starred": e.song.starred.is_some(), "autoplay": e.autoplay, "byHand": e.by_hand,
                })
            })
            .collect();
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".into());
        self.as_mut().set_queue_json(QString::from(&json));
        self.update_blend();
    }

    fn toggle_shuffle(mut self: Pin<&mut Self>) {
        let on = !self.shuffle;
        self.as_mut().set_shuffle(on);
        self.save_state();
        if let Some(mpris) = self.mpris.as_ref() {
            mpris.send(Update::Shuffle(on));
        }
        let Some(cur) = usize::try_from(self.queue_index).ok().filter(|i| *i < self.order.len()) else {
            return;
        };
        let Some(client) = self.client.clone() else { return };
        let playing = self.order[cur];
        let n = self.natural.len();
        // On: the playing song first, then the rest shuffled. Off: the
        // page's order, with the playing song at its own place.
        let (order, target) = if on {
            let mut rest: Vec<usize> = (0..n).filter(|i| *i != playing).collect();
            shuffle_in_place(&mut rest);
            (std::iter::once(playing).chain(rest).collect::<Vec<_>>(), 0)
        } else {
            ((0..n).collect::<Vec<_>>(), playing)
        };
        let url = |i: &usize| client.stream_url(&self.natural[*i].song.id);
        let before: Vec<String> = order[..target].iter().map(url).collect();
        let after: Vec<String> = order[target + 1..].iter().map(url).collect();
        if let Some(player) = self.player.as_ref()
            && let Err(e) = player.rebuild_around_current(&before, &after)
        {
            eprintln!("prism: shuffle: {e}");
            return;
        }
        let queue: Vec<QueueEntry> = order.iter().map(|&i| self.natural[i].clone()).collect();
        let ids = queue.iter().map(|e| e.song.id.clone()).collect();
        let mut rust = self.as_mut().rust_mut();
        rust.session.reorder(ids, target);
        rust.queue = queue;
        rust.order = order;
        rust.reorder_target = Some(target as i64);
        rust.queued_ahead = 0;
        self.as_mut().set_queue_index(target as i32);
        self.as_mut().publish_queue();
    }

    fn cycle_repeat(mut self: Pin<&mut Self>) {
        let next = match self.repeat.to_string().as_str() {
            "off" => "all",
            "all" => "one",
            _ => "off",
        };
        self.as_mut().apply_repeat(next);
    }

    fn apply_repeat(mut self: Pin<&mut Self>, mode: &str) {
        if let Some(player) = self.player.as_ref() {
            player.set_repeat(mode);
        }
        if let Some(mpris) = self.mpris.as_ref() {
            mpris.send(Update::Repeat(mode.to_string()));
        }
        self.as_mut().set_repeat(QString::from(mode));
        self.save_state();
        self.update_blend();
        self.as_mut().maybe_autoplay();
    }

    fn play_queue_index(self: Pin<&mut Self>, index: i32) {
        let Some(i) = usize::try_from(index).ok().filter(|i| *i < self.queue.len()) else {
            return;
        };
        if let Some(player) = self.player.as_ref() {
            player.play_index(i);
        }
    }

    fn toggle_pause(self: Pin<&mut Self>) {
        if self.queue.is_empty() {
            self.play_album(0);
            return;
        }
        if let Some(player) = self.player.as_ref() {
            player.set_paused(self.playing);
        }
    }

    fn next(self: Pin<&mut Self>) {
        if let Some(player) = self.player.as_ref() {
            player.next();
        }
    }

    fn previous(self: Pin<&mut Self>) {
        if self.player.is_none() {
            return;
        }
        // Like every player: back to the start first, then to the track before.
        if self.position > 3.0 {
            self.seek_to(0.0);
        } else if let Some(player) = self.player.as_ref() {
            player.previous();
        }
    }

    fn seek(self: Pin<&mut Self>, fraction: f64) {
        let seconds = fraction.clamp(0.0, 1.0) * self.duration;
        self.seek_to(seconds);
    }

    fn seek_to(mut self: Pin<&mut Self>, seconds: f64) {
        let Some(player) = self.player.as_ref() else { return };
        let seconds = seconds.clamp(0.0, self.duration.max(0.0));
        player.seek(seconds);
        self.as_mut().rust_mut().seek_target = Some((seconds, std::time::Instant::now()));
        self.as_mut().set_position(seconds);
    }

    fn set_output_volume(mut self: Pin<&mut Self>, volume: f64) {
        let volume = volume.clamp(0.0, 1.0);
        if let Some(player) = self.player.as_ref() {
            player.set_volume(volume);
        }
        if let Some(mpris) = self.mpris.as_ref() {
            mpris.send(Update::Volume(volume));
        }
        self.as_mut().set_volume(volume);
        self.save_state();
    }

    fn cover_url(mut self: Pin<&mut Self>, id: &QString, size: i32, radius: f64) -> QString {
        let id = id.to_string();
        if id.is_empty() {
            return QString::default();
        }
        let (size, radius) = (size.max(16) as u32, radius as f32);
        // Cards need more than the 128 px source the list rows use.
        let source = if size > 128 { 300 } else { 128 };
        let path = covers::thumb_path(&id, source, size, radius);
        if path.exists() {
            return QString::from(&covers::versioned_url(&path));
        }
        let key = format!("{id}|{size}|{radius}");
        let Some(client) = self.client.clone() else {
            return QString::default();
        };
        if self.as_mut().rust_mut().covers_pending.insert(key.clone()) {
            let qt = self.qt_thread();
            std::thread::spawn(move || {
                let ok = covers::ensure_thumb(&client, &id, source, size, radius).is_ok();
                qt.queue(move |mut this| {
                    this.as_mut().rust_mut().covers_pending.remove(&key);
                    if ok {
                        let v = this.covers_version + 1;
                        this.as_mut().set_covers_version(v);
                    }
                })
                .ok();
            });
        }
        QString::default()
    }

    /// Shows the page's cover: the 1000 px one if cached, else the small one
    /// at once and the big one when it has been fetched.
    /// Fetches a page's cover in the background and applies its colors, if
    /// the page is still the one on screen by then.
    fn apply_palette_later(self: Pin<&mut Self>, page: String, cover: String) {
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let pal = cover_palette(&client, &cover);
            qt.queue(move |mut this| {
                if this.shown.as_ref().is_some_and(|s| s.id == page) {
                    this.as_mut().set_accent(rgb(pal.accent));
                    this.as_mut().set_tint(rgb(pal.tint));
                    this.as_mut().set_colors_json(QString::from(&colors_json(&pal)));
                }
            })
            .ok();
        });
    }

    fn show_page_cover(mut self: Pin<&mut Self>) {
        let Some(shown) = self.shown.as_ref() else { return };
        let page = shown.id.clone();
        let Some(cover_id) = shown.cover_id.clone() else {
            self.as_mut().set_page_cover(QString::default());
            return;
        };
        let big = covers::path(&cover_id, 1000);
        if big.exists() {
            self.as_mut().set_page_cover(QString::from(&covers::file_url(&big)));
            return;
        }
        let small = covers::path(&cover_id, 128);
        let placeholder = if small.exists() {
            covers::file_url(&small)
        } else {
            String::new()
        };
        self.as_mut().set_page_cover(QString::from(&placeholder));
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            if let Ok(path) = covers::get(&client, &cover_id, 1000) {
                qt.queue(move |mut this| {
                    // Only if that page is still the one on screen.
                    if this.shown.as_ref().is_some_and(|s| s.id == page) {
                        this.as_mut().set_page_cover(QString::from(&covers::file_url(&path)));
                    }
                })
                .ok();
            }
        });
    }

    /// The playing song as JSON for the player bar.
    fn now_json_for(&self, index: i64) -> String {
        usize::try_from(index)
            .ok()
            .and_then(|i| self.queue.get(i))
            .map(|e| {
                // Versioned, so the URL changes once fetch_playing_cover has
                // the file: an Image given the same URL again does not retry
                // a load that failed while the file was missing.
                let cover = e
                    .song
                    .cover_art
                    .as_deref()
                    .map(|c| covers::versioned_url(&covers::path(c, 128)));
                json!({
                    "id": e.song.id, "title": e.song.title, "artist": e.song.artist,
                    "artistId": e.song.artist_id,
                    "album": e.album_name, "albumId": e.album_id, "cover": cover,
                    "coverId": e.song.cover_art,
                    "duration": e.song.duration, "starred": e.song.starred.is_some(),
                })
                .to_string()
            })
            .unwrap_or_else(|| "null".into())
    }

    /// The player bar shows the playing song's 128 px cover; songs from
    /// liked songs or a playlist may not have it cached yet.
    fn fetch_now_bio(mut self: Pin<&mut Self>) {
        let Some(client) = self.client.clone() else { return };
        let Some(artist) = usize::try_from(self.queue_index)
            .ok()
            .and_then(|i| self.queue.get(i))
            .and_then(|e| e.song.artist_id.clone())
        else {
            return;
        };
        let shown: serde_json::Value = serde_json::from_str(&self.now_bio.to_string()).unwrap_or_default();
        if shown["artistId"] == artist.as_str() {
            return;
        }
        self.as_mut()
            .set_now_bio(QString::from(&json!({ "artistId": artist, "bio": "" }).to_string()));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let bio = client.artist_bio(&artist).unwrap_or_default();
            qt.queue(move |mut this| {
                let shown: serde_json::Value = serde_json::from_str(&this.now_bio.to_string()).unwrap_or_default();
                if shown["artistId"] == artist.as_str() {
                    let json = json!({ "artistId": artist, "bio": bio }).to_string();
                    this.as_mut().set_now_bio(QString::from(&json));
                }
            })
            .ok();
        });
    }

    fn fetch_now_cover(mut self: Pin<&mut Self>) {
        let cover_id = usize::try_from(self.queue_index)
            .ok()
            .and_then(|i| self.queue.get(i))
            .and_then(|e| e.song.cover_art.clone());
        let Some(cover_id) = cover_id else {
            self.as_mut().set_now_cover(QString::default());
            return;
        };
        let big = covers::path(&cover_id, 1000);
        if big.exists() {
            self.as_mut().set_now_cover(QString::from(&covers::file_url(&big)));
            return;
        }
        // The view shows the small cover until this one is there.
        self.as_mut().set_now_cover(QString::default());
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            if let Ok(path) = covers::get(&client, &cover_id, 1000) {
                qt.queue(move |mut this| {
                    let playing = usize::try_from(this.queue_index)
                        .ok()
                        .and_then(|i| this.queue.get(i))
                        .and_then(|e| e.song.cover_art.as_deref())
                        == Some(cover_id.as_str());
                    if playing {
                        this.as_mut().set_now_cover(QString::from(&covers::file_url(&path)));
                    }
                })
                .ok();
            }
        });
    }

    fn fetch_playing_cover(self: Pin<&mut Self>) {
        let Some(client) = self.client.clone() else { return };
        let index = usize::try_from(self.queue_index).ok();
        let Some(cover_id) = index
            .and_then(|i| self.queue.get(i))
            .and_then(|e| e.song.cover_art.clone())
        else {
            return;
        };
        let cached = covers::path(&cover_id, 128).exists();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let Ok(path) = covers::get(&client, &cover_id, 128) else {
                return;
            };
            // The colors for the now-playing view come from the same small
            // cover, which costs a few milliseconds.
            let pal = std::fs::read(&path)
                .map(|b| palette::from_image(&b))
                .unwrap_or_default();
            qt.queue(move |mut this| {
                let index = this.queue_index as i64;
                let still = usize::try_from(index)
                    .ok()
                    .and_then(|i| this.queue.get(i))
                    .is_some_and(|e| e.song.cover_art.as_deref() == Some(cover_id.as_str()));
                if !still {
                    return;
                }
                this.as_mut().set_now_colors_json(QString::from(&colors_json(&pal)));
                this.as_mut().set_now_accent(rgb(pal.accent));
                // Re-publish the playing song, so the player bar's image
                // reloads now that the file is there.
                if !cached {
                    let now = this.now_json_for(index);
                    this.as_mut().set_now_json(QString::from(&now));
                }
            })
            .ok();
        });
    }

    fn is_starred(&self, id: &str) -> bool {
        if let Some(s) = self.stars.get(id) {
            return *s;
        }
        let in_list = |list: &[QueueEntry]| list.iter().find(|e| e.song.id == id).map(|e| e.song.starred.is_some());
        in_list(&self.queue)
            .or_else(|| self.shown.as_ref().and_then(|s| in_list(&s.entries)))
            .unwrap_or(false)
    }

    fn toggle_star(mut self: Pin<&mut Self>, id: &QString) {
        let Some(client) = self.client.clone() else { return };
        let id = id.to_string();
        let starred = !self.is_starred(&id);
        self.as_mut().apply_star(&id, starred);
        // Tests leave the server's likes alone.
        if std::env::var_os("PRISM_DRY_REPORTS").is_some() {
            eprintln!("prism: report SetStarred {{ id: {id:?}, starred: {starred} }}");
            return;
        }
        // Shown at once; undone if the server refuses.
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            if let Err(e) = client.set_starred(&id, starred) {
                qt.queue(move |mut this| {
                    this.as_mut().apply_star(&id, !starred);
                    this.as_mut()
                        .set_status(QString::from(&format!("Could not save the like: {e}")));
                })
                .ok();
            }
        });
    }

    fn toggle_page_star(self: Pin<&mut Self>) {
        let page: serde_json::Value = serde_json::from_str(&self.album_json.to_string()).unwrap_or_default();
        let kind = page["kind"].as_str().unwrap_or_default().to_string();
        let id = page["id"].as_str().unwrap_or_default().to_string();
        if !matches!(kind.as_str(), "album" | "artist") || id.is_empty() {
            return;
        }
        let starred = !self.stars.get(&id).copied().unwrap_or(page["starred"] == true);
        self.star_kind(kind, id, starred);
    }

    /// Likes an album or artist. `stars` holds its state from now on, shown
    /// at once and undone if the server refuses.
    fn star_kind(mut self: Pin<&mut Self>, kind: String, id: String, starred: bool) {
        let Some(client) = self.client.clone() else { return };
        self.as_mut().apply_star(&id, starred);
        if std::env::var_os("PRISM_DRY_REPORTS").is_some() {
            eprintln!("prism: report SetStarred {{ {kind}: {id:?}, starred: {starred} }}");
            return;
        }
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = client.set_starred_kind(&kind, &id, starred);
            qt.queue(move |mut this| match result {
                // The library lists liked albums and artists.
                Ok(()) => this.reload_library(),
                Err(e) => {
                    this.as_mut().apply_star(&id, !starred);
                    this.as_mut()
                        .set_status(QString::from(&format!("Could not save the like: {e}")));
                }
            })
            .ok();
        });
    }

    fn set_star(self: Pin<&mut Self>, kind: &QString, id: &QString, starred: bool) {
        let (kind, id) = (kind.to_string(), id.to_string());
        match kind.as_str() {
            "song" if self.is_starred(&id) != starred => self.toggle_star(&QString::from(&id)),
            "album" | "artist" => self.star_kind(kind, id, starred),
            _ => {}
        }
    }

    fn play_item(self: Pin<&mut Self>, kind: &QString, id: &QString) {
        let (kind, id) = (kind.to_string(), id.to_string());
        self.with_entries(kind.clone(), id.clone(), move |this, entries| {
            let source = match kind.as_str() {
                "liked" => LIKED.to_string(),
                // A hand-picked set is no page's queue.
                "songs" => String::new(),
                _ => id,
            };
            this.play_entries(entries, 0, source, None);
        });
    }

    fn queue_item(self: Pin<&mut Self>, kind: &QString, id: &QString, next: bool) {
        self.with_entries(kind.to_string(), id.to_string(), move |this, entries| {
            this.enqueue(entries, next);
        });
    }

    fn add_to_playlist(self: Pin<&mut Self>, playlist_id: &QString, kind: &QString, id: &QString) {
        let Some(client) = self.client.clone() else { return };
        let (playlist_id, kind, id) = (playlist_id.to_string(), kind.to_string(), id.to_string());
        let name = serde_json::from_str::<serde_json::Value>(&self.library_json.to_string())
            .ok()
            .and_then(|v| {
                v.as_array()?
                    .iter()
                    .find(|i| i["id"] == playlist_id.as_str())
                    .and_then(|i| i["name"].as_str().map(str::to_string))
            })
            .unwrap_or_else(|| "the playlist".into());
        let dry = std::env::var_os("PRISM_DRY_REPORTS").is_some();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let ids = if kind == "songs" {
                Ok(song_ids(&id))
            } else {
                fetch_entries(&client, &kind, &id).map(|e| e.iter().map(|e| e.song.id.clone()).collect())
            };
            let result = ids.and_then(|ids: Vec<String>| {
                if dry {
                    eprintln!(
                        "prism: report AddToPlaylist {{ playlist: {playlist_id:?}, songs: {} }}",
                        ids.len()
                    );
                    Ok(ids.len())
                } else {
                    client.add_to_playlist(&playlist_id, &ids).map(|_| ids.len())
                }
            });
            qt.queue(move |mut this| match result {
                Ok(n) => {
                    let what = if n == 1 {
                        "1 song".to_string()
                    } else {
                        format!("{n} songs")
                    };
                    this.as_mut().notify(&format!("Added {what} to {name}"));
                    // The playlist was just edited, so it moves up in the
                    // library; a page showing it gets the new songs.
                    this.as_mut().reload_library();
                    let showing = this.shown.as_ref().is_some_and(|s| s.id == playlist_id);
                    if showing && !dry {
                        this.open_playlist(&QString::from(&playlist_id));
                    }
                }
                Err(e) => this.as_mut().notify(&format!("Could not add to {name}: {e}")),
            })
            .ok();
        });
    }

    fn create_playlist(self: Pin<&mut Self>, name: &QString, kind: &QString, id: &QString) {
        let Some(client) = self.client.clone() else { return };
        let (kind, id) = (kind.to_string(), id.to_string());
        let empty = kind.is_empty();
        // "queue": the song playing and what comes after it, as the queue
        // panel shows them.
        let queued: Vec<String> = match usize::try_from(self.queue_index) {
            Ok(from) if kind == "queue" => self.queue.iter().skip(from).map(|e| e.song.id.clone()).collect(),
            _ => vec![],
        };
        let opens = empty || kind == "queue";
        let dry = std::env::var_os("PRISM_DRY_REPORTS").is_some();
        let name = match name.to_string().trim() {
            "" if empty => {
                let mine = serde_json::from_str::<serde_json::Value>(&self.library_json.to_string())
                    .ok()
                    .and_then(|v| v.as_array().cloned())
                    .unwrap_or_default()
                    .iter()
                    .filter(|i| i["kind"] == "playlist" && i["by"] == client.username())
                    .count();
                format!("My Playlist #{}", mine + 1)
            }
            "" => "New playlist".to_string(),
            n => n.to_string(),
        };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = (|| {
                let ids: Vec<String> = if empty {
                    vec![]
                } else if kind == "queue" {
                    queued
                } else {
                    fetch_entries(&client, &kind, &id)?
                        .iter()
                        .map(|e| e.song.id.clone())
                        .collect()
                };
                if dry {
                    eprintln!(
                        "prism: report CreatePlaylist {{ name: {name:?}, songs: {} }}",
                        ids.len()
                    );
                    return Ok((None, ids.len()));
                }
                let created = client.create_playlist(&name, &ids)?;
                // Without an id in the answer, the newest playlist of that
                // name is the one just made.
                let created = match created {
                    Some(id) => Some(id),
                    None => client
                        .playlists()?
                        .into_iter()
                        .filter(|p| p.name == name)
                        .max_by(|a, b| a.created.cmp(&b.created))
                        .map(|p| p.id),
                };
                Ok::<_, String>((created, ids.len()))
            })();
            qt.queue(move |mut this| match result {
                Ok((created, n)) => {
                    this.as_mut().reload_library();
                    if opens {
                        this.as_mut().notify(&if empty {
                            format!("Created {name}")
                        } else {
                            format!("Saved the queue as \"{name}\"")
                        });
                        if let Some(id) = created {
                            this.open_playlist(&QString::from(&id));
                        }
                    } else {
                        let what = if n == 1 {
                            "1 song".to_string()
                        } else {
                            format!("{n} songs")
                        };
                        this.as_mut().notify(&format!("Added {what} to {name}"));
                    }
                }
                Err(e) => this.as_mut().notify(&format!("Could not create the playlist: {e}")),
            })
            .ok();
        });
    }

    fn login(mut self: Pin<&mut Self>, url: &QString, username: &QString, password: &QString) {
        let creds = credentials::Credentials {
            url: normalize_server_url(&url.to_string()),
            username: username.to_string().trim().to_string(),
            password: password.to_string(),
        };
        if creds.url.is_empty() || creds.username.is_empty() || creds.password.is_empty() {
            self.as_mut()
                .set_login_error(QString::from("Fill in the server, your username and your password."));
            return;
        }
        self.as_mut().set_login_error(QString::default());
        self.as_mut().set_busy(true);
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = Client::new(creds.clone())
                .ping()
                .and_then(|()| credentials::store(&creds));
            qt.queue(move |mut this| {
                this.as_mut().set_busy(false);
                match result {
                    Ok(()) => this.refresh(),
                    Err(e) => this.as_mut().set_login_error(QString::from(&login_message(&e))),
                }
            })
            .ok();
        });
    }

    fn logout(mut self: Pin<&mut Self>) {
        if let Err(e) = credentials::delete() {
            self.as_mut().notify(&format!("Could not log out: {e}"));
            return;
        }
        if let Some(player) = self.player.as_ref() {
            player.stop();
        }
        let mut rust = self.as_mut().rust_mut();
        if let Some(runner) = rust.runner.as_ref() {
            runner.set_client(None);
        }
        rust.client = None;
        rust.reports = None;
        rust.queue.clear();
        rust.natural.clear();
        rust.order.clear();
        rust.shown = None;
        rust.queued_ahead = 0;
        rust.session.set_queue(vec![]);
        self.as_mut().publish_queue();
        self.as_mut().set_queue_index(-1);
        self.as_mut().set_now_json(QString::from("null"));
        self.as_mut().set_playing(false);
        self.as_mut().set_library_json(QString::from("[]"));
        self.as_mut().set_home_json(QString::from("null"));
        self.as_mut().set_genres_json(QString::from("null"));
        self.as_mut().set_username(QString::default());
        self.as_mut().set_server_url(QString::default());
        self.as_mut().set_needs_login(true);
    }

    fn set_replaygain_mode(mut self: Pin<&mut Self>, mode: &QString) {
        let mode = mode.to_string();
        if !["album", "track", "no"].contains(&mode.as_str()) {
            return;
        }
        if let Some(player) = self.player.as_ref() {
            player.set_replaygain(&mode);
        }
        self.as_mut().set_replaygain(QString::from(&mode));
        self.save_state();
    }

    fn set_output_device(mut self: Pin<&mut Self>, name: &QString) {
        self.as_mut().set_audio_device(name.clone());
        self.save_state();
        self.as_mut().reroute();
    }

    /// The device mpv plays to: the visualizer's delay loopback in front
    /// of the chosen output while a style is on, else the output itself.
    fn mpv_device(mut self: Pin<&mut Self>) -> String {
        // PRISM_AUDIO_DEVICE stands in for the chosen output, so tests can
        // play to a silent sink through the same routing.
        let device = std::env::var("PRISM_AUDIO_DEVICE").unwrap_or_else(|_| self.audio_device.to_string());
        // The loopback can only stand in front of a PipeWire output.
        let target = match device.as_str() {
            "auto" => Some(String::new()),
            d => d.strip_prefix("pipewire/").map(str::to_string),
        };
        let routed = match target {
            Some(target) if self.visualizer.to_string() != "off" => {
                self.as_mut().ensure_capture();
                self.capture.as_ref().is_some_and(|c| c.route(Some(target)))
            }
            _ => {
                if let Some(capture) = &self.capture {
                    capture.route(None);
                }
                false
            }
        };
        if routed {
            crate::capture::SYNC_DEVICE.to_string()
        } else {
            device
        }
    }

    /// Points a running mpv at mpv_device after a change of output or style.
    fn reroute(mut self: Pin<&mut Self>) {
        if self.player.is_none() {
            return;
        }
        let device = self.as_mut().mpv_device();
        if let Some(player) = self.player.as_ref() {
            player.set_audio_device(&device);
        }
    }

    fn list_audio_devices(mut self: Pin<&mut Self>) {
        // Without playback yet, a paused mpv just for the list.
        let devices = match self.player.as_ref() {
            Some(player) => player.audio_devices(),
            None => Player::new(true, "no", "auto")
                .map(|p| p.audio_devices())
                .unwrap_or_default(),
        };
        // The visualizer's own loopback is no place to choose.
        let devices: Vec<_> = devices
            .into_iter()
            .filter(|(name, _)| name != crate::capture::SYNC_DEVICE)
            .collect();
        let list: Vec<_> = devices
            .into_iter()
            .map(|(name, description)| json!({ "name": name, "description": description }))
            .collect();
        let json = serde_json::to_string(&list).unwrap_or_else(|_| "[]".into());
        self.as_mut().set_audio_devices_json(QString::from(&json));
    }

    fn set_lrclib_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        self.as_mut().set_lrclib(enabled);
        self.save_state();
    }

    fn set_translucent(mut self: Pin<&mut Self>, enabled: bool) {
        self.as_mut().set_translucent_window(enabled);
        self.save_state();
    }

    fn set_look_style(mut self: Pin<&mut Self>, look: &QString) {
        if matches!(look.to_string().as_str(), "floating" | "classic") {
            self.as_mut().set_look(look.clone());
            self.save_state();
        }
    }

    fn set_pill_glass_style(mut self: Pin<&mut Self>, glass: &QString) {
        if matches!(glass.to_string().as_str(), "liquid" | "classic") {
            self.as_mut().set_pill_glass(glass.clone());
            self.save_state();
        }
    }

    fn set_pill_item(mut self: Pin<&mut Self>, item: &QString, shown: bool) {
        match item.to_string().as_str() {
            "mini" => self.as_mut().set_pill_mini(shown),
            "sleep" => self.as_mut().set_pill_sleep(shown),
            "times" => self.as_mut().set_pill_times(shown),
            _ => return,
        }
        self.save_state();
    }

    fn set_pill_volume_style(mut self: Pin<&mut Self>, style: &QString) {
        if matches!(style.to_string().as_str(), "popup" | "inline") {
            self.as_mut().set_pill_volume(style.clone());
            self.save_state();
        }
    }

    fn set_visualizer_style(mut self: Pin<&mut Self>, style: &QString) {
        let was_off = self.visualizer.to_string() == "off";
        self.as_mut().set_visualizer(style.clone());
        self.save_state();
        if was_off != (style.to_string() == "off") {
            self.as_mut().reroute();
        }
    }

    fn set_visualizer_active(mut self: Pin<&mut Self>, active: bool) {
        if self.capture.is_none() && !active {
            return;
        }
        self.as_mut().ensure_capture();
        if let Some(capture) = &self.capture {
            capture.set_active(active);
        }
    }

    fn ensure_capture(mut self: Pin<&mut Self>) {
        if self.capture.is_none() {
            let qt = self.qt_thread();
            let capture = crate::capture::Capture::spawn(move |frame| {
                // When the samples arrived, in ms since 1970 as Date.now()
                // counts, so the UI can tell how late it shows them.
                let ms = std::time::SystemTime::now()
                    .duration_since(std::time::UNIX_EPOCH)
                    .map_or(0.0, |d| d.as_secs_f64() * 1000.0);
                let text = format!("{},{ms:.1}", frame.encode());
                let _ = qt.queue(move |this| this.set_viz_frame(QString::from(&text)));
            });
            self.as_mut().rust_mut().capture = Some(capture);
        }
    }

    fn set_crossfade_seconds(mut self: Pin<&mut Self>, seconds: f64) {
        let seconds = seconds.clamp(0.0, 12.0);
        if let Some(player) = self.player.as_ref() {
            player.set_crossfade(seconds);
        }
        self.as_mut().set_crossfade(seconds);
        self.save_state();
    }

    fn set_fades_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        if let Some(player) = self.player.as_ref() {
            player.set_fades(enabled);
        }
        self.as_mut().set_fades(enabled);
        self.save_state();
    }

    /// Tells the player whether the next song may blend into this one: not
    /// when it is the next track of the same album, which may run straight
    /// into it (a live record, a DJ mix).
    fn update_blend(&self) {
        let Some(player) = self.player.as_ref() else { return };
        let Ok(i) = usize::try_from(self.queue_index) else {
            return;
        };
        let next = match self.queue.get(i + 1) {
            Some(next) => Some(next),
            None if self.repeat.to_string() == "all" => self.queue.first(),
            None => None,
        };
        let (Some(current), Some(next)) = (self.queue.get(i), next) else {
            return;
        };
        player.set_blend_next(!follows_on(current, next));
    }

    fn equalizer(&self) -> Vec<f64> {
        eq_gains(&serde_json::from_str::<Vec<f64>>(&self.equalizer_json.to_string()).unwrap_or_default())
    }

    fn set_equalizer_gains(mut self: Pin<&mut Self>, gains: &QString) {
        let gains = eq_gains(&serde_json::from_str::<Vec<f64>>(&gains.to_string()).unwrap_or_default());
        if let Some(player) = self.player.as_ref() {
            player.set_equalizer(&gains);
        }
        self.as_mut()
            .set_equalizer_json(QString::from(&serde_json::to_string(&gains).unwrap_or_default()));
        self.save_state();
    }

    fn set_notifications_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        self.as_mut().set_notifications(enabled);
        self.save_state();
    }

    fn set_tray_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        self.as_mut().set_tray_icon(enabled);
        if enabled {
            self.as_mut().start_tray();
        } else {
            // Dropping it takes the icon off the bus.
            self.as_mut().rust_mut().tray = None;
        }
        self.save_state();
    }

    fn set_close_to_tray_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        self.as_mut().set_close_to_tray(enabled);
        self.save_state();
    }

    fn start_tray(mut self: Pin<&mut Self>) {
        if self.tray.is_some() {
            return;
        }
        let qt = self.qt_thread();
        let tray = Tray::spawn(move |action| {
            qt.queue(move |mut this| match action {
                tray::Action::PlayPause => this.on_mpris_command(Command::PlayPause),
                tray::Action::Next => this.on_mpris_command(Command::Next),
                tray::Action::Previous => this.on_mpris_command(Command::Previous),
                _ => this.as_mut().tray_action(QString::from(action.name())),
            })
            .ok();
        });
        self.as_mut().rust_mut().tray = Some(tray);
        self.update_tray();
    }

    fn update_tray(self: Pin<&mut Self>) {
        let Some(tray) = self.tray.as_ref() else { return };
        let now: serde_json::Value = serde_json::from_str(&self.now_json.to_string()).unwrap_or_default();
        let text = |k: &str| now[k].as_str().unwrap_or_default().to_string();
        tray.now(&text("title"), &text("artist"), self.playing);
    }

    fn raise_main_window(self: Pin<&mut Self>, except: &QString) {
        qobject::raise_window(except);
    }

    fn notify_track(self: Pin<&mut Self>) {
        let Some(entry) = usize::try_from(self.queue_index).ok().and_then(|i| self.queue.get(i)) else {
            return;
        };
        let (title, artist, album) = (
            entry.song.title.clone(),
            entry.song.artist.clone(),
            entry.album_name.clone(),
        );
        let cover_id = entry.song.cover_art.clone();
        let client = self.client.clone();
        let qt = self.qt_thread();
        // The cover is usually on disk already: the player bar fetched it.
        std::thread::spawn(move || {
            let image = client
                .zip(cover_id)
                .and_then(|(client, id)| covers::get(&client, &id, 128).ok())
                .map(|p| p.to_string_lossy().into_owned());
            qt.queue(move |this| {
                if let Some(mpris) = this.mpris.as_ref() {
                    mpris.send(Update::Notify {
                        title,
                        artist,
                        album,
                        image,
                    });
                }
            })
            .ok();
        });
    }

    fn collapse_sidebar(mut self: Pin<&mut Self>, collapsed: bool) {
        self.as_mut().set_sidebar_collapsed(collapsed);
        self.save_state();
    }

    fn fade_to_sleep(self: Pin<&mut Self>, seconds: f64) {
        if let Some(player) = self.player.as_ref() {
            player.fade_to_sleep(seconds);
        }
    }

    fn cancel_sleep(self: Pin<&mut Self>) {
        if let Some(player) = self.player.as_ref() {
            player.cancel_sleep();
        }
    }

    fn set_autoplay_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        self.as_mut().set_autoplay(enabled);
        self.save_state();
        if enabled {
            self.maybe_autoplay();
        }
    }

    /// With two songs or fewer left and repeat off, fetches songs like the
    /// one playing and appends them, so the music does not stop.
    fn maybe_autoplay(mut self: Pin<&mut Self>) {
        if !self.autoplay || self.autoplay_pending || self.repeat.to_string() != "off" {
            return;
        }
        let Some(cur) = usize::try_from(self.queue_index).ok().filter(|i| *i < self.queue.len()) else {
            return;
        };
        if self.queue.len() - 1 - cur > 1 {
            return;
        }
        let Some(client) = self.client.clone() else { return };
        let seed = self.queue[cur].song.clone();
        let exclude: std::collections::HashSet<String> = self
            .queue
            .iter()
            .map(|e| e.song.id.clone())
            .chain(self.played.iter().cloned())
            .collect();
        self.as_mut().rust_mut().autoplay_pending = true;
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let songs = similar_to(&client, &seed, &exclude, 20);
            qt.queue(move |mut this| {
                this.as_mut().rust_mut().autoplay_pending = false;
                if songs.is_empty() {
                    return;
                }
                let entries = songs
                    .into_iter()
                    .map(|song| QueueEntry {
                        autoplay: true,
                        ..entry_for(song)
                    })
                    .collect();
                this.append_to_queue(entries);
            })
            .ok();
        });
    }

    /// Puts songs at the end of the queue, after everything else.
    fn append_to_queue(mut self: Pin<&mut Self>, entries: Vec<QueueEntry>) {
        let Some(client) = self.client.clone() else { return };
        let Some(cur) = usize::try_from(self.queue_index).ok() else {
            return;
        };
        let at = self.queue.len();
        let urls: Vec<String> = entries.iter().map(|e| client.stream_url(&e.song.id)).collect();
        if let Some(player) = self.player.as_ref()
            && player.insert_at(&urls, at).is_err()
        {
            return;
        }
        let n = entries.len();
        let mut rust = self.as_mut().rust_mut();
        let base = rust.natural.len();
        rust.natural.extend(entries.iter().cloned());
        rust.order.extend(base..base + n);
        rust.queue.extend(entries);
        let ids = rust.queue.iter().map(|e| e.song.id.clone()).collect();
        rust.session.reorder(ids, cur);
        self.as_mut().publish_queue();
    }

    fn start_radio(self: Pin<&mut Self>, kind: &QString, id: &QString) {
        let Some(client) = self.client.clone() else { return };
        let (kind, id) = (kind.to_string(), id.to_string());
        let exclude: std::collections::HashSet<String> = self.played.iter().cloned().collect();
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = (|| {
                // The radio starts with the song itself, or the artist's
                // most played one.
                let seed = match kind.as_str() {
                    "song" => client.song(&id)?,
                    "artist" => {
                        let artist = client.artist(&id)?;
                        client
                            .top_songs(&artist.name, 1)?
                            .into_iter()
                            .next()
                            .ok_or("no songs for this artist")?
                    }
                    _ => return Err(format!("no radio for a {kind}")),
                };
                let mut skip = exclude;
                skip.insert(seed.id.clone());
                let mut songs = vec![seed.clone()];
                songs.extend(similar_to(&client, &seed, &skip, 30));
                Ok::<_, String>((seed, songs))
            })();
            qt.queue(move |mut this| match result {
                Ok((seed, songs)) => {
                    let entries = songs.into_iter().map(entry_for).collect();
                    this.as_mut().notify(&format!("Radio from {}", seed.title));
                    this.play_entries(entries, 0, "radio".into(), None);
                }
                Err(e) => this.as_mut().notify(&format!("Could not start a radio: {e}")),
            })
            .ok();
        });
    }

    fn remove_from_queue(mut self: Pin<&mut Self>, index: i32) {
        let Some(cur) = usize::try_from(self.queue_index).ok() else {
            return;
        };
        let Some(index) = usize::try_from(index)
            .ok()
            .filter(|i| *i > cur && *i < self.queue.len())
        else {
            return;
        };
        if let Some(player) = self.player.as_ref()
            && let Err(e) = player.remove(index)
        {
            self.as_mut().notify(&format!("Could not remove: {e}"));
            return;
        }
        let mut rust = self.as_mut().rust_mut();
        let (queue, order, natural) = remove_entry(
            std::mem::take(&mut rust.queue),
            std::mem::take(&mut rust.order),
            std::mem::take(&mut rust.natural),
            index,
        );
        rust.queue = queue;
        rust.order = order;
        rust.natural = natural;
        if index <= cur + rust.queued_ahead {
            rust.queued_ahead = rust.queued_ahead.saturating_sub(1);
        }
        let ids = rust.queue.iter().map(|e| e.song.id.clone()).collect();
        rust.session.reorder(ids, cur);
        self.as_mut().publish_queue();
    }

    fn move_in_queue(mut self: Pin<&mut Self>, from: i32, to: i32) {
        let Some(cur) = usize::try_from(self.queue_index).ok() else {
            return;
        };
        let len = self.queue.len();
        let valid = |i: i32| usize::try_from(i).ok().filter(|i| *i > cur && *i < len);
        let (Some(from), Some(to)) = (valid(from), valid(to)) else {
            return;
        };
        if from == to {
            return;
        }
        if let Some(player) = self.player.as_ref()
            && let Err(e) = player.move_entry(from, to)
        {
            self.as_mut().notify(&format!("Could not move: {e}"));
            return;
        }
        let mut rust = self.as_mut().rust_mut();
        let entry = rust.queue.remove(from);
        rust.queue.insert(to, entry);
        let slot = rust.order.remove(from);
        rust.order.insert(to, slot);
        let ids = rust.queue.iter().map(|e| e.song.id.clone()).collect();
        rust.session.reorder(ids, cur);
        self.as_mut().publish_queue();
    }

    fn clear_queue(mut self: Pin<&mut Self>) {
        let Some(cur) = usize::try_from(self.queue_index).ok().filter(|i| *i < self.queue.len()) else {
            return;
        };
        if let Some(player) = self.player.as_ref() {
            for index in (cur + 1..self.queue.len()).rev() {
                if let Err(e) = player.remove(index) {
                    self.as_mut().notify(&format!("Could not clear: {e}"));
                    return;
                }
            }
        }
        let mut rust = self.as_mut().rust_mut();
        rust.queue.truncate(cur + 1);
        // What is left plays in the order shown; shuffle starts over from it.
        rust.natural = rust.queue.clone();
        rust.order = (0..rust.queue.len()).collect();
        rust.queued_ahead = 0;
        let ids = rust.queue.iter().map(|e| e.song.id.clone()).collect();
        rust.session.reorder(ids, cur);
        self.as_mut().publish_queue();
        self.as_mut().notify("Cleared the queue");
        self.as_mut().maybe_autoplay();
    }

    fn fetch_lyrics(mut self: Pin<&mut Self>) {
        let Some(client) = self.client.clone() else { return };
        let Some(song) = usize::try_from(self.queue_index)
            .ok()
            .and_then(|i| self.queue.get(i))
            .map(|e| e.song.clone())
        else {
            return;
        };
        let shown: serde_json::Value = serde_json::from_str(&self.lyrics_json.to_string()).unwrap_or_default();
        if shown["id"] == song.id.as_str() {
            return;
        }
        let lrclib = self.lrclib;
        let loading = json!({ "id": song.id, "loading": true }).to_string();
        self.as_mut().set_lyrics_json(QString::from(&loading));
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let found = crate::lyrics::find(&client, &song, lrclib);
            let json = json!({
                "id": song.id, "source": found.source, "synced": found.synced, "lines": found.lines,
            })
            .to_string();
            qt.queue(move |mut this| {
                // Only if the song is still the one asked about.
                let still: serde_json::Value = serde_json::from_str(&this.lyrics_json.to_string()).unwrap_or_default();
                if still["id"] == song.id.as_str() {
                    this.as_mut().set_lyrics_json(QString::from(&json));
                }
            })
            .ok();
        });
    }

    fn rename_playlist(self: Pin<&mut Self>, id: &QString, name: &QString) {
        let (id, name) = (id.to_string(), name.to_string().trim().to_string());
        if name.is_empty() {
            return;
        }
        self.edit_playlist(id.clone(), format!("Renamed to {name}"), move |c| {
            c.rename_playlist(&id, &name)
        });
    }

    fn delete_playlist(self: Pin<&mut Self>, id: &QString) {
        let id = id.to_string();
        let target = id.clone();
        self.edit_playlist(id, "Deleted the playlist".into(), move |c| c.delete_playlist(&target));
    }

    fn remove_from_playlist(self: Pin<&mut Self>, id: &QString, index: i32) {
        let Ok(index) = usize::try_from(index) else { return };
        let id = id.to_string();
        let target = id.clone();
        self.edit_playlist(id, "Removed from the playlist".into(), move |c| {
            c.remove_from_playlist(&target, index)
        });
    }

    /// Runs a playlist change on the server, then reloads the library and,
    /// if the playlist is on screen and still exists, its page.
    fn edit_playlist(
        self: Pin<&mut Self>,
        id: String,
        done: String,
        change: impl FnOnce(&Client) -> Result<(), String> + Send + 'static,
    ) {
        let Some(client) = self.client.clone() else { return };
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = change(&client);
            qt.queue(move |mut this| match result {
                Ok(()) => {
                    this.as_mut().notify(&done);
                    this.as_mut().reload_library();
                    let showing = this.shown.as_ref().is_some_and(|s| s.id == id);
                    if showing && !done.starts_with("Deleted") {
                        this.open_playlist(&QString::from(&id));
                    }
                }
                Err(e) => this.as_mut().notify(&format!("Could not change the playlist: {e}")),
            })
            .ok();
        });
    }

    /// Fetches an item's songs off the GUI thread, then hands them to `then`
    /// on it.
    fn with_entries(
        self: Pin<&mut Self>,
        kind: String,
        id: String,
        then: impl FnOnce(Pin<&mut Self>, Vec<QueueEntry>) + Send + 'static,
    ) {
        let Some(client) = self.client.clone() else { return };
        // Songs picked on the page on screen are already loaded.
        if kind == "songs"
            && let Some(entries) = self.shown.as_ref().and_then(|s| pick_entries(&s.entries, &id))
        {
            then(self, entries);
            return;
        }
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            let result = fetch_entries(&client, &kind, &id);
            qt.queue(move |mut this| match result {
                Ok(entries) if !entries.is_empty() => then(this, entries),
                Ok(_) => this.as_mut().notify("Nothing to play there"),
                Err(e) => this.as_mut().notify(&e),
            })
            .ok();
        });
    }

    /// Puts songs into the queue after the one playing. With nothing
    /// playing they become the queue.
    fn enqueue(mut self: Pin<&mut Self>, entries: Vec<QueueEntry>, next: bool) {
        let Some(cur) = usize::try_from(self.queue_index).ok().filter(|i| *i < self.queue.len()) else {
            self.play_entries(entries, 0, String::new(), None);
            return;
        };
        let Some(client) = self.client.clone() else { return };
        let entries: Vec<QueueEntry> = entries.into_iter().map(|e| QueueEntry { by_hand: true, ..e }).collect();
        let n = entries.len();
        let at = if next {
            cur + 1
        } else {
            cur + 1 + self.queued_ahead.min(self.queue.len() - cur - 1)
        };
        let urls: Vec<String> = entries.iter().map(|e| client.stream_url(&e.song.id)).collect();
        if let Some(player) = self.player.as_ref()
            && let Err(e) = player.insert_at(&urls, at)
        {
            self.as_mut().notify(&format!("Could not queue: {e}"));
            return;
        }
        let mut rust = self.as_mut().rust_mut();
        let base = rust.natural.len();
        rust.natural.extend(entries.iter().cloned());
        rust.order.splice(at..at, base..base + n);
        rust.queue.splice(at..at, entries);
        rust.queued_ahead += n;
        let ids = rust.queue.iter().map(|e| e.song.id.clone()).collect();
        rust.session.reorder(ids, cur);
        self.as_mut().publish_queue();
        let what = if n == 1 {
            "1 song".to_string()
        } else {
            format!("{n} songs")
        };
        self.as_mut().notify(&if next {
            format!("Playing {what} next")
        } else {
            format!("Added {what} to the queue")
        });
    }

    fn notify(mut self: Pin<&mut Self>, text: &str) {
        self.as_mut().set_notice(QString::from(text));
        let count = self.notice_count + 1;
        self.as_mut().set_notice_count(count);
    }

    fn reload_library(self: Pin<&mut Self>) {
        let qt = self.qt_thread();
        std::thread::spawn(move || {
            if let Ok((_, library, _, dropped)) = load_library() {
                // The setter skips an unchanged library, so the sidebar
                // keeps its scroll position.
                qt.queue(move |mut this| {
                    this.as_mut().set_library_json(QString::from(&library));
                    // Redrawn playlist covers: every cover binding asks again
                    // and fetches the dropped ones.
                    if dropped {
                        let v = this.covers_version + 1;
                        this.as_mut().set_covers_version(v);
                    }
                })
                .ok();
            }
        });
    }

    fn apply_star(mut self: Pin<&mut Self>, id: &str, starred: bool) {
        self.as_mut().rust_mut().stars.insert(id.to_string(), starred);
        let json = serde_json::to_string(&self.stars).unwrap_or_else(|_| "{}".into());
        self.as_mut().set_star_changes(QString::from(&json));
    }

    fn on_mpris_command(mut self: Pin<&mut Self>, command: Command) {
        match command {
            Command::PlayPause => self.toggle_pause(),
            Command::Play | Command::Pause | Command::Stop => {
                let pause = !matches!(command, Command::Play);
                if let Some(player) = self.player.as_ref() {
                    player.set_paused(pause);
                }
            }
            Command::Next => self.next(),
            Command::Previous => self.previous(),
            Command::SeekBy(d) => {
                let to = self.position + d;
                self.seek_to(to);
            }
            Command::SeekTo(s) => self.seek_to(s),
            Command::Volume(v) => self.as_mut().set_output_volume(v),
            Command::Shuffle(on) => {
                if on != self.shuffle {
                    self.toggle_shuffle();
                }
            }
            Command::Repeat(mode) => self.apply_repeat(mode),
        }
    }

    fn publish_status(&self) {
        if let Some(mpris) = self.mpris.as_ref() {
            mpris.send(Update::Status {
                playing: self.playing,
                has_track: self.session.current_id().is_some(),
            });
        }
    }

    fn on_player_event(mut self: Pin<&mut Self>, event: PlayerEvent) {
        let reports = match event {
            PlayerEvent::Position(p) => {
                if let Some((target, at)) = self.seek_target {
                    let arrived = (p - target).abs() < 1.5;
                    if !arrived && at.elapsed() < std::time::Duration::from_secs(1) {
                        return;
                    }
                    self.as_mut().rust_mut().seek_target = None;
                }
                self.as_mut().set_position(p);
                if let Some(mpris) = self.mpris.as_ref() {
                    mpris.send(Update::Position(p));
                }
                self.as_mut().rust_mut().session.on_position(p)
            }
            PlayerEvent::Duration(d) => {
                self.as_mut().set_duration(d);
                if d > 0.0
                    && let Some(p) = self.as_mut().rust_mut().pending_seek.take()
                {
                    if let Some(player) = self.player.as_ref() {
                        player.seek(p);
                    }
                    self.as_mut().rust_mut().seek_target = Some((p, std::time::Instant::now()));
                    self.as_mut().set_position(p);
                }
                self.as_mut().rust_mut().session.on_duration(d);
                vec![]
            }
            PlayerEvent::Paused(p) => {
                self.as_mut().rust_mut().paused = p;
                let has_track = self.session.current_id().is_some();
                self.as_mut().set_playing(!p && has_track);
                self.publish_status();
                self.as_mut().rust_mut().session.on_paused(p)
            }
            PlayerEvent::Index(i) => {
                if let Some(target) = self.reorder_target {
                    if i != target {
                        return;
                    }
                    self.as_mut().rust_mut().reorder_target = None;
                }
                // Moving forward plays hand-queued songs first.
                let step = usize::try_from(i as i32 - self.queue_index).unwrap_or(0);
                let ahead = self.queued_ahead.saturating_sub(step);
                self.as_mut().rust_mut().queued_ahead = ahead;
                let reports = self.as_mut().rust_mut().session.on_index(i, Session::now());
                let now = self.now_json_for(i);
                let has_track = now != "null";
                self.as_mut().fetch_playing_cover();
                if let Some(mpris) = self.mpris.as_ref() {
                    let entry = usize::try_from(i).ok().and_then(|i| self.queue.get(i).map(|e| (i, e)));
                    mpris.send(match entry {
                        Some((index, e)) => Update::Track {
                            index,
                            title: e.song.title.clone(),
                            artist: e.song.artist.clone(),
                            album: e.album_name.clone(),
                            art: e.cover.clone(),
                            seconds: e.song.duration as f64,
                        },
                        None => Update::NoTrack,
                    });
                }
                self.as_mut().set_queue_index(i as i32);
                if let Some(id) = usize::try_from(i)
                    .ok()
                    .and_then(|i| self.queue.get(i))
                    .map(|e| e.song.id.clone())
                {
                    let played = &mut self.as_mut().rust_mut().played;
                    played.push_back(id);
                    if played.len() > 200 {
                        played.pop_front();
                    }
                }
                self.as_mut().maybe_autoplay();
                self.as_mut().set_now_json(QString::from(&now));
                self.as_mut().set_position(0.0);
                let playing = has_track && !self.paused;
                self.as_mut().set_playing(playing);
                self.publish_status();
                self.update_blend();
                reports
            }
            PlayerEvent::Idle(idle) => {
                if idle {
                    self.as_mut().set_playing(false);
                    self.publish_status();
                }
                vec![]
            }
            PlayerEvent::Seeked => {
                if let (Some(mpris), Some(player)) = (self.mpris.as_ref(), self.player.as_ref()) {
                    mpris.send(Update::Seeked(player.position()));
                }
                self.as_mut().rust_mut().session.on_seeked()
            }
            PlayerEvent::Error(e) => {
                eprintln!("prism: {e}");
                vec![]
            }
        };
        if let Some(tx) = self.reports.as_ref() {
            for r in reports {
                let _ = tx.send(r);
            }
        }
    }
}

/// One thread sends reports to the server in order, so a slow request never
/// blocks the UI and saves never overtake each other.
/// `next` is the track after `current` on the same album, on the same disc
/// or the first of the next one.
/// The ids in a "songs" item: a JSON array, as the page's selection sends.
fn song_ids(json: &str) -> Vec<String> {
    serde_json::from_str(json).unwrap_or_default()
}

/// The page's entries for the picked songs, in the order picked; None when
/// one of them is not on the page.
fn pick_entries(entries: &[QueueEntry], json: &str) -> Option<Vec<QueueEntry>> {
    song_ids(json)
        .iter()
        .map(|id| entries.iter().find(|e| &e.song.id == id).cloned())
        .collect()
}

/// Ten gains in dB between -12 and 12, whatever the saved list held.
fn eq_gains(saved: &[f64]) -> Vec<f64> {
    (0..10)
        .map(|i| saved.get(i).copied().unwrap_or(0.0).clamp(-12.0, 12.0))
        .collect()
}

fn follows_on(current: &QueueEntry, next: &QueueEntry) -> bool {
    if current.album_id.is_empty() || current.album_id != next.album_id {
        return false;
    }
    let (Some(track), Some(next_track)) = (current.song.track, next.song.track) else {
        return false;
    };
    let disc = current.song.disc_number.unwrap_or(1);
    let next_disc = next.song.disc_number.unwrap_or(1);
    (next_disc == disc && next_track == track + 1) || (next_disc == disc + 1 && next_track == 1)
}

fn spawn_reporter(client: Arc<Client>) -> Sender<Report> {
    let (tx, rx) = mpsc::channel::<Report>();
    // Tests set PRISM_DRY_REPORTS so they neither count plays nor overwrite
    // the saved queue (which the Discord status reads).
    let dry = std::env::var_os("PRISM_DRY_REPORTS").is_some();
    std::thread::spawn(move || {
        for report in rx {
            if dry {
                eprintln!("prism: report {report:?}");
                continue;
            }
            let result = match &report {
                Report::NowPlaying { id, started_ms } => client.scrobble(id, *started_ms, false),
                Report::Scrobble { id, started_ms } => client.scrobble(id, *started_ms, true),
                Report::SaveQueue {
                    ids,
                    current,
                    position_ms,
                } => client.save_play_queue(ids, current, *position_ms),
            };
            if let Err(e) = result {
                eprintln!("prism: report failed: {e}");
            }
        }
    });
    tx
}

/// The client, the library as JSON, the album to start on, and whether
/// covers of changed playlists were dropped from the cache.
type Library = (Arc<Client>, String, Option<String>, bool);

/// One entry of the sidebar library.
struct LibraryItem {
    kind: &'static str,
    id: String,
    name: String,
    /// "Playlist", "Album", "EP", "Single", "Compilation" or "Artist".
    label: &'static str,
    /// Owner of a playlist, artist of an album; empty for artists.
    by: String,
    /// Playlists: last change; albums and artists: when they were liked.
    date: String,
    cover_art: Option<String>,
}

fn album_label(types: &[String]) -> &'static str {
    let has = |t: &str| types.iter().any(|x| x.eq_ignore_ascii_case(t));
    if has("ep") {
        "EP"
    } else if has("single") {
        "Single"
    } else if has("compilation") && !has("album") {
        "Compilation"
    } else {
        "Album"
    }
}

fn load_library() -> Result<Library, String> {
    let creds = credentials::load()?.ok_or("No server login stored. Run `prism login`.")?;
    let client = Arc::new(Client::new(creds));
    // getPlaylists also lists other users' public playlists (Aurral makes
    // new ones public); the library holds only your own, like Spotify's.
    let playlists: Vec<_> = client
        .playlists()?
        .into_iter()
        .filter(|p| p.owner.is_empty() || p.owner.eq_ignore_ascii_case(client.username()))
        .collect();
    let starred = client.starred()?;

    let mut items: Vec<LibraryItem> = Vec::new();
    let mut dropped = false;
    for p in playlists {
        if let (Some(cover), Some(changed)) = (&p.cover_art, &p.changed) {
            dropped |= covers::forget_if_changed(cover, changed);
        }
        items.push(LibraryItem {
            kind: "playlist",
            date: p.changed.clone().or(p.created.clone()).unwrap_or_default(),
            id: p.id,
            name: p.name,
            label: "Playlist",
            by: p.owner,
            cover_art: p.cover_art,
        });
    }
    for a in starred.albums {
        items.push(LibraryItem {
            kind: "album",
            label: album_label(&a.release_types),
            date: a.starred.unwrap_or_default(),
            id: a.id,
            name: a.name,
            by: a.artist,
            cover_art: a.cover_art,
        });
    }
    for a in starred.artists {
        items.push(LibraryItem {
            kind: "artist",
            label: "Artist",
            date: a.starred.unwrap_or_default(),
            id: a.id,
            name: a.name,
            by: String::new(),
            cover_art: a.cover_art,
        });
    }
    // ISO 8601 timestamps sort as strings; newest first.
    items.sort_by(|a, b| b.date.cmp(&a.date));

    // Covers are not fetched here: the rows ask for them as they show
    // (cover_url), so a long library starts as fast as a short one.
    let list: Vec<_> = items
        .iter()
        .map(|i| {
            json!({
                "kind": i.kind, "id": i.id, "name": i.name, "label": i.label,
                "by": i.by, "date": i.date, "coverId": i.cover_art,
            })
        })
        .collect();

    // The first page is the newest album on the server; tools/shot can pick
    // another one with ALBUM=n.
    let pick = std::env::var("PRISM_ALBUM")
        .ok()
        .and_then(|n| n.parse::<usize>().ok())
        .unwrap_or(0);
    let newest = client.album_list("newest", (pick + 1).max(1) as u32)?;
    let first = newest.get(pick).or(newest.first()).map(|a| a.id.clone());
    Ok((client, serde_json::to_string(&list).unwrap_or_default(), first, dropped))
}

fn load_album(client: &Client, id: &str) -> Result<(String, palette::Palette, Shown), String> {
    let album = client.album(id)?;
    // Colors from the small cover: decoding the 1000 px one for 48x48
    // samples took most of a second. The big one loads separately
    // (show_page_cover), so the page does not wait for it.
    let pal = album
        .cover_art
        .as_deref()
        .map(|c| cover_palette(client, c))
        .unwrap_or_default();
    let cover = album
        .cover_art
        .as_deref()
        .map(|c| covers::file_url(&covers::path(c, 128)));
    let multi_disc = album.song.iter().filter_map(|s| s.disc_number).max().unwrap_or(1) > 1;
    let tracks: Vec<_> = album
        .song
        .iter()
        .map(|s| {
            json!({
                "id": s.id, "title": s.title, "artist": s.artist, "artistId": s.artist_id,
                "track": s.track, "disc": s.disc_number, "duration": s.duration,
                "format": s.suffix.as_deref().map(str::to_uppercase),
                "bitRate": s.bit_rate, "starred": s.starred.is_some(),
            })
        })
        .collect();
    let json = json!({
        "kind": "album", "id": album.id, "name": album.name, "artist": album.artist,
        "artistId": album.artist_id, "starred": album.starred.is_some(),
        "year": album.year, "genre": album.genre, "duration": album.duration,
        "cover": cover.clone(), "multiDisc": multi_disc, "tracks": tracks,
    });
    let entries = album
        .song
        .iter()
        .map(|song| QueueEntry {
            song: song.clone(),
            album_id: album.id.clone(),
            album_name: album.name.clone(),
            cover: cover.clone(),
            autoplay: false,
            by_hand: false,
        })
        .collect();
    Ok((
        json.to_string(),
        pal,
        Shown {
            id: album.id.clone(),
            cover_id: album.cover_art.clone(),
            entries,
        },
    ))
}

/// Takes the song at `index` (in play order) out of the queue, out of the
/// page order it came from, and out of the map between the two.
fn remove_entry<T>(
    mut queue: Vec<T>,
    mut order: Vec<usize>,
    mut natural: Vec<T>,
    index: usize,
) -> (Vec<T>, Vec<usize>, Vec<T>) {
    queue.remove(index);
    let gone = order.remove(index);
    if gone < natural.len() {
        natural.remove(gone);
    }
    for slot in order.iter_mut() {
        if *slot > gone {
            *slot -= 1;
        }
    }
    (queue, order, natural)
}

/// What people type for a server: "music.example.org", with or without
/// https://, a trailing slash or the API's /rest.
fn normalize_server_url(input: &str) -> String {
    let mut url = input.trim().trim_end_matches('/').to_string();
    if url.is_empty() {
        return url;
    }
    if !url.contains("://") {
        url = format!("https://{url}");
    }
    url.strip_suffix("/rest").map(str::to_string).unwrap_or(url)
}

/// A failed login in words for the login page.
fn login_message(error: &str) -> String {
    if error.contains("server error 40") || error.contains("server error 41") {
        "Wrong username or password.".into()
    } else if error.contains("Secret Service") {
        format!("Could not save the login in the keyring: {error}")
    } else {
        format!("Could not reach the server: {error}")
    }
}

/// Up to `count` songs like `seed` that are not in `exclude`: songs like the
/// song first, then like its artist, then random ones from the library so
/// there is always something.
fn similar_to(client: &Client, seed: &Song, exclude: &std::collections::HashSet<String>, count: usize) -> Vec<Song> {
    let mut out: Vec<Song> = Vec::new();
    let take = |songs: Vec<Song>, out: &mut Vec<Song>| {
        for s in songs {
            if out.len() >= count {
                break;
            }
            if !exclude.contains(&s.id) && !out.iter().any(|o| o.id == s.id) {
                out.push(s);
            }
        }
    };
    take(client.similar_songs(&seed.id, 50).unwrap_or_default(), &mut out);
    if out.len() < count / 2
        && let Some(artist) = seed.artist_id.as_deref()
    {
        take(client.similar_songs2(artist, 50).unwrap_or_default(), &mut out);
    }
    if out.len() < 5 {
        take(client.random_songs(50).unwrap_or_default(), &mut out);
    }
    out
}

/// A song as a queue entry, with the small cover MPRIS shows.
fn entry_for(song: Song) -> QueueEntry {
    QueueEntry {
        album_id: song.album_id.clone().unwrap_or_default(),
        album_name: song.album.clone(),
        cover: song
            .cover_art
            .as_deref()
            .map(|c| covers::file_url(&covers::path(c, 128))),
        song,
        autoplay: false,
        by_hand: false,
    }
}

/// The songs behind a menu item: a song, an album, a playlist, an artist's
/// top songs, or the liked songs newest first.
fn fetch_entries(client: &Client, kind: &str, id: &str) -> Result<Vec<QueueEntry>, String> {
    let songs = match kind {
        "song" => vec![client.song(id)?],
        "songs" => song_ids(id)
            .iter()
            .map(|id| client.song(id))
            .collect::<Result<_, _>>()?,
        "album" => client.album(id)?.song,
        "playlist" => client.playlist(id)?.entry,
        "artist" => client.top_songs(&client.artist(id)?.name, 10)?,
        "genre" => client.random_songs_in(id, GENRE_MIX)?,
        "liked" => {
            let mut songs = client.starred_songs()?;
            songs.sort_by(|a, b| b.starred.cmp(&a.starred));
            songs
        }
        _ => return Err(format!("cannot play a {kind}")),
    };
    Ok(songs.into_iter().map(entry_for).collect())
}

/// The id the liked-songs page goes by, in `queue_source` and the page JSON.
const LIKED: &str = "liked";

fn load_liked(client: &Client) -> Result<(String, palette::Palette, Shown), String> {
    let mut songs = client.starred_songs()?;
    // ISO 8601 timestamps sort as strings; newest like first.
    songs.sort_by(|a, b| b.starred.cmp(&a.starred));
    // The page takes its colors from the most recently liked song.
    let pal = songs
        .first()
        .and_then(|s| s.cover_art.as_deref())
        .map(|id| cover_palette(client, id));
    mixed_page(
        LIKED,
        "liked",
        "Liked Songs",
        "",
        songs,
        true,
        None,
        pal.unwrap_or_default(),
    )
}

fn load_playlist(client: &Client, id: &str) -> Result<(String, palette::Palette, Shown), String> {
    let t0 = std::time::Instant::now();
    let playlist = client.playlist(id)?;
    let t1 = t0.elapsed();
    // Colors from the small cover; the big one loads separately.
    let pal = playlist
        .cover_art
        .as_deref()
        .map(|c| cover_palette(client, c))
        .unwrap_or_default();
    let t2 = t0.elapsed();
    let page = mixed_page(
        &playlist.id,
        "playlist",
        &playlist.name,
        &playlist.owner,
        playlist.entry,
        false,
        playlist.cover_art.clone(),
        pal,
    );
    if std::env::var_os("PRISM_TIMING").is_some() {
        eprintln!(
            "prism: playlist {} ms getPlaylist, {} ms palette, {} ms total",
            t1.as_millis(),
            (t2 - t1).as_millis(),
            t0.elapsed().as_millis()
        );
    }
    page
}

fn load_artist(client: &Client, id: &str) -> Result<(String, palette::Palette, Shown), String> {
    let t0 = std::time::Instant::now();
    let artist = client.artist(id)?;
    let t1 = t0.elapsed();
    let top = client.top_songs(&artist.name, 10).unwrap_or_default();
    let t2 = t0.elapsed();
    let bio = client.artist_bio(id);
    let t3 = t0.elapsed();
    // Artist pictures may come from outside the library, and the server can
    // take seconds to fetch one the first time. The page does not wait: an
    // uncached picture's colors are applied once it arrives (open_page).
    let pal = artist
        .cover_art
        .as_deref()
        .filter(|c| covers::path(c, 128).exists())
        .map(|c| cover_palette(client, c))
        .unwrap_or_default();
    if std::env::var_os("PRISM_TIMING").is_some() {
        eprintln!(
            "prism: artist {} ms getArtist, {} ms getTopSongs, {} ms getArtistInfo2, {} ms palette",
            t1.as_millis(),
            (t2 - t1).as_millis(),
            (t3 - t2).as_millis(),
            (t0.elapsed() - t3).as_millis()
        );
    }

    // Newest first; albums before singles and EPs.
    let mut albums = artist.album.clone();
    albums.sort_by(|a, b| b.year.cmp(&a.year).then(a.name.cmp(&b.name)));
    let release = |a: &crate::subsonic::ArtistAlbum| {
        json!({
            "id": a.id, "name": a.name, "year": a.year, "coverId": a.cover_art,
            "type": album_label(&a.release_types),
        })
    };
    let is_album = |a: &&crate::subsonic::ArtistAlbum| matches!(album_label(&a.release_types), "Album" | "Compilation");
    let full: Vec<_> = albums.iter().filter(is_album).map(release).collect();
    let short: Vec<_> = albums.iter().filter(|a| !is_album(a)).map(release).collect();

    let (json, _, mut shown) = mixed_page(
        &artist.id,
        "artist",
        &artist.name,
        "",
        top,
        false,
        artist.cover_art.clone(),
        pal,
    )?;
    let mut page: serde_json::Value = serde_json::from_str(&json).map_err(|e| e.to_string())?;
    page["albums"] = json!(full);
    page["singles"] = json!(short);
    page["releaseCount"] = json!(albums.len());
    page["bio"] = json!(bio);
    page["starred"] = json!(artist.starred.is_some());
    shown.id = artist.id.clone();
    Ok((page.to_string(), pal, shown))
}

/// Songs in a genre mix.
const GENRE_MIX: u32 = 50;
/// Genre tiles on the search page. Tags with few albums are mostly noise
/// (one release tagged "//***"), so only the biggest genres get a tile.
const GENRE_TILES: usize = 48;

/// The biggest genres, each with the cover and colors of one of its albums.
fn load_genres(client: &Client) -> Result<String, String> {
    let mut genres = client.genres()?;
    genres.retain(|g| g.album_count > 0 && !g.value.trim().is_empty());
    genres.sort_by(|a, b| b.album_count.cmp(&a.album_count).then(a.value.cmp(&b.value)));
    genres.truncate(GENRE_TILES);
    // Albums carry several genres, so the first album of "Electronic" is
    // often the first of "Breakcore" too. Each genre gets the first of its
    // albums whose cover no bigger genre took. Eight requests at a time keep
    // the first load near a second without flooding the server.
    let in_chunks = |work: &(dyn Fn(usize) -> serde_json::Value + Sync)| -> Vec<serde_json::Value> {
        let mut out = Vec::with_capacity(genres.len());
        for chunk in (0..genres.len()).collect::<Vec<_>>().chunks(8) {
            out.extend(std::thread::scope(|s| {
                let jobs: Vec<_> = chunk.iter().map(|&i| s.spawn(move || work(i))).collect();
                jobs.into_iter()
                    .map(|j| j.join().unwrap_or_default())
                    .collect::<Vec<_>>()
            }));
        }
        out
    };
    let candidates = in_chunks(&|i| {
        let albums = client.albums_by_genre(&genres[i].value, 8).unwrap_or_default();
        json!(albums.into_iter().filter_map(|a| a.cover_art).collect::<Vec<_>>())
    });
    let mut taken = std::collections::HashSet::new();
    let covers: Vec<Option<String>> = candidates
        .iter()
        .map(|c| {
            let list: Vec<String> = serde_json::from_value(c.clone()).unwrap_or_default();
            let pick = list.iter().find(|c| !taken.contains(*c)).or(list.first()).cloned();
            if let Some(p) = &pick {
                taken.insert(p.clone());
            }
            pick
        })
        .collect();
    let tiles = in_chunks(&|i| {
        let (g, cover) = (&genres[i], &covers[i]);
        let pal = cover.as_deref().map(|c| cover_palette(client, c)).unwrap_or_default();
        let [r, gr, b] = pal.accent;
        json!({
            "name": g.value, "albums": g.album_count, "songs": g.song_count,
            "coverId": cover, "color": format!("#{r:02x}{gr:02x}{b:02x}"),
        })
    });
    Ok(json!(tiles).to_string())
}

/// A genre's page: a random mix of its songs on top, its albums below.
fn load_genre(client: &Client, name: &str) -> Result<(String, palette::Palette, Shown), String> {
    let (songs, albums, counts) = std::thread::scope(|s| {
        let songs = s.spawn(|| client.random_songs_in(name, GENRE_MIX));
        let albums = s.spawn(|| client.albums_by_genre(name, 500));
        let counts = s.spawn(|| client.genres().ok()?.into_iter().find(|g| g.value == name));
        (
            songs.join().unwrap_or_else(|_| Err("getRandomSongs failed".into())),
            albums.join().unwrap_or_else(|_| Err("getAlbumList2 failed".into())),
            counts.join().ok().flatten(),
        )
    });
    let (songs, mut albums) = (songs?, albums?);
    // Newest first; the server's order is by artist, which starts a big
    // genre with one artist's whole discography.
    albums.sort_by(|a, b| b.year.cmp(&a.year).then(a.name.cmp(&b.name)));
    // The page takes its colors from the most colorful of the first covers:
    // a black-and-white one would turn the whole page grey.
    let (cover, pal) = std::thread::scope(|s| {
        let jobs: Vec<_> = albums
            .iter()
            .filter_map(|a| a.cover_art.clone())
            .take(6)
            .map(|c| s.spawn(move || (cover_palette(client, &c), c)))
            .collect();
        jobs.into_iter()
            .filter_map(|j| j.join().ok())
            .max_by(|a, b| saturation(a.0.accent).total_cmp(&saturation(b.0.accent)))
            .map(|(pal, c)| (Some(c), pal))
            .unwrap_or_default()
    });
    let cards: Vec<_> = albums
        .iter()
        .map(|a| json!({ "id": a.id, "name": a.name, "year": a.year, "coverId": a.cover_art, "artist": a.artist }))
        .collect();
    let (json, _, mut shown) = mixed_page(name, "genre", name, "", songs, false, cover, pal)?;
    let mut page: serde_json::Value = serde_json::from_str(&json).map_err(|e| e.to_string())?;
    page["albums"] = json!(cards);
    page["albumCount"] = json!(counts.as_ref().map_or(albums.len() as u32, |g| g.album_count));
    page["songCount"] = json!(counts.as_ref().map(|g| g.song_count));
    shown.id = name.to_string();
    Ok((page.to_string(), pal, shown))
}

/// HSL saturation of a color, 0 to 1.
fn saturation([r, g, b]: [u8; 3]) -> f32 {
    let (max, min) = (r.max(g).max(b) as f32 / 255.0, r.min(g).min(b) as f32 / 255.0);
    let l = (max + min) / 2.0;
    if max == min {
        0.0
    } else {
        (max - min) / (1.0 - (2.0 * l - 1.0).abs())
    }
}

fn cover_palette(client: &Client, cover_id: &str) -> palette::Palette {
    covers::get(client, cover_id, 128)
        .ok()
        .and_then(|p| std::fs::read(p).ok())
        .map(|b| palette::from_image(&b))
        .unwrap_or_default()
}

/// The home page's album shelves: recently played, most played, newest.
fn load_home(client: &Client) -> String {
    let lists = std::thread::scope(|s| {
        let get = |kind: &'static str| s.spawn(move || client.album_list(kind, 14).unwrap_or_default());
        let (recent, frequent, newest) = (get("recent"), get("frequent"), get("newest"));
        (
            recent.join().unwrap_or_default(),
            frequent.join().unwrap_or_default(),
            newest.join().unwrap_or_default(),
        )
    });
    let shelf = |albums: &[crate::subsonic::AlbumSummary]| -> Vec<serde_json::Value> {
        albums
            .iter()
            .map(|a| json!({ "id": a.id, "name": a.name, "sub": a.artist, "coverId": a.cover_art }))
            .collect()
    };
    json!({ "recent": shelf(&lists.0), "frequent": shelf(&lists.1), "newest": shelf(&lists.2) }).to_string()
}

fn search_page(query: &str, found: crate::subsonic::Found) -> (String, Vec<QueueEntry>) {
    let songs: Vec<_> = found
        .songs
        .iter()
        .map(|s| {
            json!({
                "id": s.id, "title": s.title, "artist": s.artist, "artistId": s.artist_id,
                "album": s.album, "albumId": s.album_id, "coverId": s.cover_art,
                "duration": s.duration, "starred": s.starred.is_some(),
            })
        })
        .collect();
    let artists: Vec<_> = found
        .artists
        .iter()
        .map(|a| json!({ "id": a.id, "name": a.name, "coverId": a.cover_art, "type": "Artist" }))
        .collect();
    let albums: Vec<_> = found
        .albums
        .iter()
        .map(|a| {
            json!({
                "id": a.id, "name": a.name, "coverId": a.cover_art, "year": a.year,
                "artist": a.artist, "type": album_label(&a.release_types),
            })
        })
        .collect();
    let entries = found
        .songs
        .iter()
        .map(|song| QueueEntry {
            song: song.clone(),
            album_id: song.album_id.clone().unwrap_or_default(),
            album_name: song.album.clone(),
            cover: song
                .cover_art
                .as_deref()
                .map(|c| covers::file_url(&covers::path(c, 128))),
            autoplay: false,
            by_hand: false,
        })
        .collect();
    let json = json!({ "query": query, "songs": songs, "artists": artists, "albums": albums });
    (json.to_string(), entries)
}

/// A page of songs from different albums (liked songs, a playlist). Covers
/// are not fetched here: rows ask for theirs as they show (`cover_url`), and
/// the player bar's cover is fetched when its song starts.
#[allow(clippy::too_many_arguments)]
fn mixed_page(
    id: &str,
    kind: &str,
    name: &str,
    owner: &str,
    songs: Vec<Song>,
    show_added: bool,
    cover_id: Option<String>,
    pal: palette::Palette,
) -> Result<(String, palette::Palette, Shown), String> {
    let big_cover = |s: &Song| s.cover_art.as_deref().map(|c| covers::file_url(&covers::path(c, 128)));
    let tracks: Vec<_> = songs
        .iter()
        .map(|s| {
            json!({
                "id": s.id, "title": s.title, "artist": s.artist, "artistId": s.artist_id,
                "album": s.album, "albumId": s.album_id, "coverId": s.cover_art,
                "duration": s.duration, "format": s.suffix.as_deref().map(str::to_uppercase),
                "starred": s.starred.is_some(),
                "added": if show_added { s.starred.clone() } else { None },
            })
        })
        .collect();
    let duration: i32 = songs.iter().map(|s| s.duration).sum();
    let json = json!({
        "kind": kind, "id": id, "name": name, "owner": owner,
        "duration": duration, "tracks": tracks,
    });
    let entries = songs
        .iter()
        .map(|song| QueueEntry {
            song: song.clone(),
            album_id: song.album_id.clone().unwrap_or_default(),
            album_name: song.album.clone(),
            cover: big_cover(song),
            autoplay: false,
            by_hand: false,
        })
        .collect();
    Ok((
        json.to_string(),
        pal,
        Shown {
            id: id.to_string(),
            cover_id,
            entries,
        },
    ))
}

/// Fisher-Yates with a xorshift generator seeded from the OS.
fn shuffle_in_place(items: &mut [usize]) {
    let mut seed = [0u8; 8];
    let _ = getrandom::fill(&mut seed);
    let mut x = u64::from_le_bytes(seed) | 1;
    for i in (1..items.len()).rev() {
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        let j = (x % (i as u64 + 1)) as usize;
        items.swap(i, j);
    }
}

#[cfg(test)]
mod tests {
    use super::{QueueEntry, follows_on, remove_entry};

    fn track(album: &str, disc: i32, track: i32) -> QueueEntry {
        let song = serde_json::from_value(serde_json::json!({
            "id": format!("{album}-{disc}-{track}"), "title": "t",
            "albumId": album, "track": track, "discNumber": disc,
        }))
        .unwrap();
        QueueEntry {
            song,
            album_id: album.into(),
            album_name: String::new(),
            cover: None,
            autoplay: false,
            by_hand: false,
        }
    }

    #[test]
    fn only_the_next_track_of_the_same_album_follows_on() {
        assert!(follows_on(&track("a", 1, 3), &track("a", 1, 4)));
        assert!(follows_on(&track("a", 1, 12), &track("a", 2, 1)));
        assert!(!follows_on(&track("a", 1, 3), &track("a", 1, 5)));
        assert!(!follows_on(&track("a", 1, 3), &track("b", 1, 4)));
        assert!(!follows_on(&track("", 1, 3), &track("", 1, 4)));
    }

    #[test]
    fn normalizes_what_people_type_for_a_server() {
        use super::normalize_server_url as n;
        assert_eq!(n("music.example.org"), "https://music.example.org");
        assert_eq!(n(" https://music.example.org/rest/ "), "https://music.example.org");
        assert_eq!(n("http://10.0.0.2:4533/"), "http://10.0.0.2:4533");
        assert_eq!(n(""), "");
    }

    #[test]
    fn removing_from_a_shuffled_queue_keeps_the_page_order_in_step() {
        // Page order a b c d, shuffled to c a d b.
        let natural = vec!["a", "b", "c", "d"];
        let order = vec![2, 0, 3, 1];
        let queue: Vec<_> = order.iter().map(|&i| natural[i]).collect();
        let (queue, order, natural) = remove_entry(queue, order, natural, 2);
        assert_eq!(queue, vec!["c", "a", "b"]);
        assert_eq!(natural, vec!["a", "b", "c"]);
        let rebuilt: Vec<_> = order.iter().map(|&i| natural[i]).collect();
        assert_eq!(rebuilt, queue);
    }
}
