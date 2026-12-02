import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Chatties

ApplicationWindow {
    id: window
    visible: true
    width: 1180
    height: 740
    minimumWidth: 820
    minimumHeight: 540
    title: qsTr("Chatties")
    color: Theme.background

    Material.theme: Material.Dark
    Material.accent: Theme.accent
    Material.primary: Theme.accent
    Material.background: Theme.surface

    property bool loggedIn: false
    property var  servers: []
    property int  userId: 0

    AuthView {
        anchors.fill: parent
        visible: !window.loggedIn
        opacity: visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }

    ChatView {
        anchors.fill: parent
        visible: window.loggedIn
        opacity: visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        servers: window.servers
        userId: window.userId
    }

    Connections {
        target: chatClient
        function onAuthOk(userId, username, displayName, avatarUrl, bio) {
            window.userId = userId
            window.loggedIn = true
        }
        function onDisconnected() {
            window.loggedIn = false
            window.servers = []
        }
        function onLoggedOut() {
            window.loggedIn = false
            window.servers = []
        }
        function onServersReceived(servers) { window.servers = servers }
    }
}
