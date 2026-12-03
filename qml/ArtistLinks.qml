import QtQuick
import dev.pxldi.prism

// An artist credit where every named artist is a link of its own: "A & B",
// "A feat. B", "A, B x C". The joiners stay as plain text. Servers often
// keep such a credit as one unknown artist, so prism splits it: the first
// name uses the id the server gave, the others are looked up by name.
Text {
    id: root

    property string credit
    // The credit's first artist, when the server knows it.
    property string artistId
    property bool linked: true

    // Names at even places, joiners at odd ones.
    readonly property var parts: credit.split(/( & |, | feat\. | feat | ft\. | featuring | with | x )/i)
    readonly property bool several: parts.length > 1

    function esc(s) {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
    function open(i) {
        // The server's own id, when it belongs to a real artist (not one it
        // made up from the whole credit).
        if (i === 0 && artistId !== "" && !artistId.startsWith("artist:name:"))
            Backend.openArtist(artistId);
        else
            Backend.openArtistNamed(parts[i], credit);
    }

    // One name: plain text that underlines on hover and elides. Several:
    // rich text, the only kind whose links can go without an underline
    // until hovered; it cannot elide, so a long credit is clipped.
    textFormat: several && linked ? Text.RichText : Text.PlainText
    clip: several && linked
    font.underline: !several && linked && hover.hovered
    text: {
        if (!several || !linked)
            return credit;
        const c = root.color.toString();
        let out = "<style>a { text-decoration: none; color: " + c + "; }</style>";
        for (let i = 0; i < parts.length; i++) {
            const part = esc(parts[i]);
            if (i % 2 === 1 || parts[i].trim() === "")
                out += part;
            else
                out += '<a href="' + i + '">' + (hoveredLink === String(i) ? "<u>" + part + "</u>" : part) + "</a>";
        }
        return out;
    }

    onLinkActivated: link => open(parseInt(link))

    HoverHandler {
        id: hover
        enabled: root.linked
        cursorShape: root.several ? (root.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor)
                                  : Qt.PointingHandCursor
    }
    TapHandler {
        enabled: root.linked && !root.several
        onTapped: root.open(0)
    }
}
