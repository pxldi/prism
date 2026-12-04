pragma Singleton
import QtQuick

// 24x24 SVG paths and time formatting shared by the views.
QtObject {
    readonly property string play: "M8 5.14v13.72a1 1 0 0 0 1.52.85l10.6-6.86a1 1 0 0 0 0-1.7L9.52 4.29A1 1 0 0 0 8 5.14z"
    readonly property string pause: "M7 5h3.2v14H7zM13.8 5H17v14h-3.2z"
    readonly property string next: "M6 6.5v11a.8.8 0 0 0 1.25.66L15 12.66a.8.8 0 0 0 0-1.32L7.25 5.84A.8.8 0 0 0 6 6.5zM16.5 6h2v12h-2z"
    readonly property string prev: "M18 6.5v11a.8.8 0 0 1-1.25.66L9 12.66a.8.8 0 0 1 0-1.32l7.75-5.5A.8.8 0 0 1 18 6.5zM5.5 6h2v12h-2z"
    readonly property string shuffle: "M10.59 9.17 5.41 4 4 5.41l5.17 5.17zM14.5 4l2.04 2.04L4 18.59 5.41 20 17.96 7.46 20 9.5V4zm.33 9.41-1.41 1.41 3.13 3.13L14.5 20H20v-5.5l-2.04 2.04z"
    readonly property string repeat: "M7 7h10v3l4-4-4-4v3H5v6h2zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2z"
    // Same outline as heartOutline, so liking does not move the icon.
    readonly property string heart: "M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"
    readonly property string heartOutline: "M16.5 3c-1.74 0-3.41.81-4.5 2.09C10.91 3.81 9.24 3 7.5 3 4.42 3 2 5.42 2 8.5c0 3.78 3.4 6.86 8.55 11.54L12 21.35l1.45-1.32C18.6 15.36 22 12.28 22 8.5 22 5.42 19.58 3 16.5 3zm-4.4 15.55-.1.1-.1-.1C7.14 14.24 4 11.39 4 8.5 4 6.5 5.5 5 7.5 5c1.54 0 3.04.99 3.57 2.36h1.87C13.46 5.99 14.96 5 16.5 5c2 0 3.5 1.5 3.5 3.5 0 2.89-3.14 5.74-7.9 10.05z"
    readonly property string home: "M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8z"
    readonly property string search: "M15.5 14h-.79l-.28-.27A6.47 6.47 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"
    readonly property string library: "M4 4h2.2v16H4zM9 4h2.2v16H9zM13.6 4.9l2.1-.7 4.9 15.1-2.1.7z"
    readonly property string volume: "M3 9v6h4l5 5V4L7 9zm13.5 3A4.5 4.5 0 0 0 14 7.97v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z"
    readonly property string clock: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm0 18a8 8 0 1 1 0-16 8 8 0 0 1 0 16zm.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z"
    readonly property string more: "M6 10a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm6 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm6 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4z"
    readonly property string back: "M15.41 7.41 14 6l-6 6 6 6 1.41-1.41L10.83 12z"
    readonly property string forward: "M8.59 16.59 10 18l6-6-6-6-1.41 1.41L13.17 12z"
    readonly property string minimize: "M6 11.25h12v1.5H6z"
    readonly property string maximize: "M6.5 6.5h11v11h-11zM8 8v8h8V8z"
    readonly property string restore: "M8.5 5h10.5v10.5h-2.5v-1.5h1V6.5H10v1H8.5zM5 8.5h10.5V19H5zm1.5 1.5v7.5H14V10z"
    // Points left: folds the sidebar; turned around, unfolds it.
    readonly property string fold: "M17.59 18 19 16.59 14.42 12 19 7.41 17.59 6l-6 6zM11 18l1.41-1.41L7.83 12l4.58-4.59L11 6l-6 6z"
    readonly property string moon: "M12.34 2.02C6.59 1.82 2 6.42 2 12c0 5.52 4.48 10 10 10 3.71 0 6.93-2.02 8.66-5.02-7.51-.25-12.09-8.43-8.32-14.96z"
    readonly property string pin: "M16 9V4h1c.55 0 1-.45 1-1s-.45-1-1-1H7c-.55 0-1 .45-1 1s.45 1 1 1h1v5c0 1.66-1.34 3-3 3v2h5.97v7l1 1 1-1v-7H19v-2c-1.66 0-3-1.34-3-3z"
    readonly property string openFull: "M21 11V3h-8l3.29 3.29-10 10L3 13v8h8l-3.29-3.29 10-10z"
    readonly property string miniPlayer: "M19 11h-8v6h8v-6zm4 8V4.98C23 3.88 22.1 3 21 3H3c-1.1 0-2 .88-2 1.98V19c0 1.1.9 2 2 2h18c1.1 0 2-.9 2-2zm-2 .02H3V4.97h18v14.05z"
    readonly property string collapse: "M7.41 8.59 12 13.17l4.59-4.58L18 10l-6 6-6-6z"
    readonly property string close: "M7.05 6 6 7.05 10.95 12 6 16.95 7.05 18 12 13.05 16.95 18 18 16.95 13.05 12 18 7.05 16.95 6 12 10.95z"
    readonly property string repeatOne: "M7 7h10v3l4-4-4-4v3H5v6h2zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2zm-4-2V9h-1l-2 1v1h1.5v4z"
    readonly property string edit: "M4 17.25V20h2.75L17.8 8.95l-2.75-2.75zM20.7 6.04a1 1 0 0 0 0-1.41l-1.33-1.34a1 1 0 0 0-1.41 0l-1.05 1.05 2.75 2.75z"
    readonly property string trash: "M7 4V3h10v1h4v2H3V4zm-1 4h12l-1 13H7zm4 2v9h1.5v-9zm2.5 0v9H14v-9z"
    readonly property string mic: "M12 14a3 3 0 0 0 3-3V5a3 3 0 0 0-6 0v6a3 3 0 0 0 3 3zm5-3a5 5 0 0 1-10 0H5a7 7 0 0 0 6 6.92V21h2v-3.08A7 7 0 0 0 19 11z"
    readonly property string settings: "M19.14 12.94c.04-.3.06-.61.06-.94 0-.32-.02-.64-.07-.94l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.49.49 0 0 0-.59-.22l-2.39.96c-.5-.38-1.03-.7-1.62-.94l-.36-2.54a.48.48 0 0 0-.48-.41h-3.84a.48.48 0 0 0-.47.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96a.48.48 0 0 0-.59.22L2.74 8.87a.48.48 0 0 0 .12.61l2.03 1.58c-.05.3-.09.63-.09.94s.02.64.07.94l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.47-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32a.49.49 0 0 0-.12-.61zM12 15.6a3.6 3.6 0 1 1 0-7.2 3.6 3.6 0 0 1 0 7.2z"
    readonly property string radio: "M12 10a2 2 0 1 1 0 4 2 2 0 0 1 0-4zm-4.95-2.95 1.41 1.41a5 5 0 0 0 0 7.08l-1.41 1.41a7 7 0 0 1 0-9.9zm9.9 0a7 7 0 0 1 0 9.9l-1.41-1.41a5 5 0 0 0 0-7.08zM4.22 4.22l1.41 1.42a9 9 0 0 0 0 12.72l-1.41 1.42a11 11 0 0 1 0-15.56zm15.56 0a11 11 0 0 1 0 15.56l-1.41-1.42a9 9 0 0 0 0-12.72z"
    readonly property string plus: "M11 5h2v6h6v2h-6v6h-2v-6H5v-2h6z"
    readonly property string person: "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zm0 2c-3.3 0-8 1.7-8 5v1h16v-1c0-3.3-4.7-5-8-5z"
    readonly property string info: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm0 18a8 8 0 1 1 0-16 8 8 0 0 1 0 16zM11 10h2v7h-2zm0-3h2v2h-2z"
    readonly property string disc: "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zm0 12.5a3.5 3.5 0 1 1 0-7 3.5 3.5 0 0 1 0 7zm0-4.5a1 1 0 1 0 0 2 1 1 0 0 0 0-2z"
    readonly property string playNext: "M3 6h12v2H3zm0 5h8v2H3zm0 5h8v2H3zm11-5v8l7-4z"
    readonly property string queue: "M3 6h12v2H3zm0 5h12v2H3zm0 5h8v2H3zm14-5v8.2a2.5 2.5 0 1 0 2 2.45V13h3v-2z"

    function duration(seconds) {
        if (!seconds || seconds < 0)
            return "0:00";
        var m = Math.floor(seconds / 60);
        var s = Math.floor(seconds % 60);
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    // data: URL of an icon path as SVG in one color. Built once per path
    // and color: list rows ask for the same few icons over and over.
    property var svgCache: ({})
    function svgUrl(path, color) {
        const key = path + "|" + color;
        let url = svgCache[key];
        if (url === undefined) {
            url = "data:image/svg+xml;utf8," + encodeURIComponent(
                '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill-rule="evenodd" fill="rgb('
                + Math.round(color.r * 255) + ',' + Math.round(color.g * 255) + ',' + Math.round(color.b * 255)
                + ')" fill-opacity="' + color.a.toFixed(3) + '" d="' + path + '"/></svg>');
            svgCache[key] = url;
        }
        return url;
    }

    // "Today", "Yesterday", "3 days ago", else the date.
    function relativeDate(iso) {
        if (!iso)
            return "";
        const d = new Date(iso);
        const day = 24 * 3600 * 1000;
        const today = new Date();
        today.setHours(0, 0, 0, 0);
        const days = Math.floor((today - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / day);
        if (days <= 0)
            return qsTr("Today");
        if (days === 1)
            return qsTr("Yesterday");
        if (days < 7)
            return qsTr("%1 days ago").arg(days);
        return Qt.formatDate(d, "d MMM yyyy");
    }

    function longDuration(seconds) {
        var h = Math.floor(seconds / 3600);
        var m = Math.round((seconds % 3600) / 60);
        return h > 0 ? h + " hr " + m + " min" : m + " min";
    }
}
