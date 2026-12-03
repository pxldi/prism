import QtQuick
import dev.pxldi.prism

// Asks before something that cannot be undone, such as deleting a playlist.
// The window dims; Escape or a click outside cancels, Return confirms.
Item {
    id: root

    required property Item backdrop
    property Item blurSource: null
    property Item tintSource: null
    property string edge: "plain"
    property color accent
    property var coverColors: []

    property bool opened: false
    property string title
    property string text
    property string action
    property var accepted: null

    function ask(title, text, action, onAccept) {
        root.title = title;
        root.text = text;
        root.action = action;
        accepted = onAccept;
        opened = true;
    }
    function finish(ok) {
        opened = false;
        if (ok && accepted)
            accepted();
        accepted = null;
    }

    visible: opened || dim.opacity > 0

    Shortcut { sequence: "Escape"; enabled: root.opened; onActivated: root.finish(false) }
    Shortcut { sequences: ["Return", "Enter"]; enabled: root.opened; onActivated: root.finish(true) }

    Rectangle {
        id: dim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        opacity: root.opened ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        HoverHandler { enabled: root.opened; blocking: true }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: root.finish(false)
            onWheel: wheel => wheel.accepted = true
        }
    }

    GlassPanel {
        id: panel
        backdrop: root.backdrop
        blurSource: root.blurSource
        tintSource: root.tintSource
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        fill: Qt.rgba(0.06, 0.06, 0.09, 0.82)
        radius: 20
        blocking: true
        width: 420
        height: column.implicitHeight + 48
        x: Math.round((root.width - width) / 2)
        y: Math.round((root.height - height) / 2)
        opacity: dim.opacity
        scale: root.opened ? 1 : 0.97
        Behavior on scale { NumberAnimation { duration: Theme.fast; easing.type: Easing.OutQuad } }

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        Column {
            id: column
            x: 24; y: 24
            width: parent.width - 48
            spacing: 10
            Text {
                width: parent.width
                text: root.title
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 20
                font.weight: Font.Bold
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                text: root.text
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 14
                wrapMode: Text.WordWrap
            }
            Item { width: 1; height: 8 }
            Row {
                anchors.right: parent.right
                spacing: 10
                DialogButton { label: qsTr("Cancel"); onClicked: root.finish(false) }
                DialogButton { label: root.action; strong: true; onClicked: root.finish(true) }
            }
        }
    }

    component DialogButton: Rectangle {
        id: button
        property string label
        property bool strong: false
        signal clicked
        width: buttonText.implicitWidth + 36
        height: 40
        radius: 20
        color: strong ? (area.containsMouse ? Qt.lighter("#ff5a6a", 1.1) : "#ff5a6a")
                      : (area.containsMouse ? Theme.hover : "transparent")
        border.width: strong ? 0 : 1
        border.color: Qt.rgba(1, 1, 1, 0.2)
        Behavior on color { ColorAnimation { duration: Theme.fast } }
        Text {
            id: buttonText
            anchors.centerIn: parent
            text: button.label
            color: button.strong ? "#16070a" : Theme.text
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: Font.Bold
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }
}
