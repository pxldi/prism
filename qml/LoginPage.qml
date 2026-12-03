import QtQuick
import QtQuick.Window
import dev.pxldi.prism

// The first start, or after logging out: server, username and password.
// prism checks them against the server before they go to the keyring.
Item {
    id: root

    required property Item backdrop
    property Item blurSource: null
    property string edge: "plain"
    property color accent
    property var coverColors: []

    function submit() {
        if (!Backend.busy)
            Backend.login(server.text, user.text, password.text);
    }
    onVisibleChanged: if (visible) Qt.callLater(() => (server.text === "" ? server : password).forceActiveFocus())

    // The app behind stays out of sight; the empty space moves the window.
    Rectangle {
        anchors.fill: parent
        radius: Window.window ? Window.window.windowRadius ?? 0 : 0
        color: Qt.rgba(0.04, 0.04, 0.06, 0.55)
        // Covers the app: nothing below takes clicks or hover. A press on
        // the empty space moves the window.
        HoverHandler { blocking: true }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: mouse => { if (mouse.button === Qt.LeftButton) root.Window.window.startSystemMove(); }
        }
    }

    GlassPanel {
        id: card
        backdrop: root.backdrop
        blurSource: root.blurSource
        edge: root.edge
        accent: root.accent
        coverColors: root.coverColors
        fill: Qt.rgba(0.06, 0.06, 0.09, 0.7)
        radius: 26
        blocking: true
        width: 420
        height: column.implicitHeight + 64
        anchors.centerIn: parent

        Column {
            id: column
            x: 32; y: 32
            width: parent.width - 64
            spacing: 12

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "qrc:/qt/qml/dev/pxldi/prism/icons/dev.pxldi.prism.png"
                sourceSize: Qt.size(176, 176)
                width: 88; height: 88
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Connect to your server")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.Bold
            }
            Text {
                width: parent.width
                bottomPadding: 8
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Any Subsonic or OpenSubsonic server. The login is kept in your keyring.")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            Field { id: server; width: parent.width; placeholder: qsTr("Server, e.g. music.example.org"); next: user }
            Field { id: user; width: parent.width; placeholder: qsTr("Username"); next: password }
            Field { id: password; width: parent.width; placeholder: qsTr("Password"); secret: true }

            Text {
                width: parent.width
                visible: Backend.loginError !== ""
                text: Backend.loginError
                color: "#ff8a95"
                font.family: Theme.font
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }

            Rectangle {
                width: parent.width
                height: 44
                radius: 22
                color: button.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent
                opacity: Backend.busy ? 0.7 : 1
                Behavior on color { ColorAnimation { duration: Theme.fast } }
                Text {
                    anchors.centerIn: parent
                    text: Backend.busy ? qsTr("Connecting…") : qsTr("Log in")
                    color: "#0d0e14"
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
                MouseArea {
                    id: button
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.submit()
                }
            }
        }
    }

    component Field: Rectangle {
        id: field
        property string placeholder
        property bool secret: false
        property Item next: null
        property alias text: input.text
        function forceActiveFocus() { input.forceActiveFocus(); }
        height: 44
        radius: 12
        color: Qt.rgba(1, 1, 1, input.activeFocus ? 0.12 : 0.07)
        border.width: 1
        border.color: input.activeFocus ? Qt.alpha(root.accent, 0.6) : Qt.rgba(1, 1, 1, 0.1)
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            selectionColor: Qt.alpha(root.accent, 0.5)
            font.family: Theme.font
            font.pixelSize: 15
            echoMode: field.secret ? TextInput.Password : TextInput.Normal
            clip: true
            Keys.onReturnPressed: field.next ? field.next.forceActiveFocus() : root.submit()
            Keys.onEnterPressed: field.next ? field.next.forceActiveFocus() : root.submit()
            Keys.onTabPressed: if (field.next) field.next.forceActiveFocus()
        }
        Text {
            anchors.left: input.left
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: field.placeholder
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: 15
        }
    }
}
