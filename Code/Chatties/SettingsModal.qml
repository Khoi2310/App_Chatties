import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Popup {
    id: root
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(820, Overlay.overlay.width - 48) : 760
    height: Overlay.overlay ? Math.min(580, Overlay.overlay.height - 48) : 520
    modal: true
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    property int    activeTab: 0    // 0: My Profile, 1: Appearance, 2: Server Endpoint
    property string username: ""
    property string currentDisplayName: ""
    property string currentBio: ""
    property string currentAvatarUrl: ""
    property string userStatus: "online"

    property string draftDisplayName: ""
    property string draftBio: ""
    property string draftAvatarUrl: ""

    readonly property bool hasUnsavedProfile:
        draftDisplayName !== currentDisplayName
        || draftBio !== currentBio
        || draftAvatarUrl !== currentAvatarUrl

    signal saveProfileRequested(string displayName, string bio, string avatarUrl)
    signal uploadAvatarFileRequested()
    signal openPresetAvatarRequested()
    signal logoutRequested()

    function openModal() {
        root.draftDisplayName = root.currentDisplayName
        root.draftBio = root.currentBio
        root.draftAvatarUrl = root.currentAvatarUrl
        cfgHostField.text = chatClient.serverHost
        cfgPortField.text = String(chatClient.serverPort)
        cfgMediaField.text = String(chatClient.mediaPort)
        root.activeTab = 0
        root.open()
    }

    function applySelectedAvatar(url) {
        root.draftAvatarUrl = url
    }

    background: Rectangle {
        color: Theme.background
        radius: 12
        border.color: Theme.divider
        clip: true
    }

    contentItem: RowLayout {
        spacing: 0

        // ════════════ CỘT TRÁI: MENU SETTINGS KIỂU DISCORD ════════════
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 206
            color: Theme.surface
            radius: 12

            // Vuông góc bên phải để liền mạch với nội dung
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 12
                color: Theme.surface
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 4

                Label {
                    text: qsTr("USER SETTINGS")
                    color: Theme.textMuted
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 0.6
                    Layout.leftMargin: 8
                    Layout.bottomMargin: 4
                }

                Repeater {
                    model: [
                        { idx: 0, icon: "👤", label: qsTr("My Profile") },
                        { idx: 1, icon: "🎨", label: qsTr("Appearance") },
                        { idx: 2, icon: "🌐", label: qsTr("Connection") }
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        height: 34
                        radius: 6
                        readonly property bool selected: root.activeTab === modelData.idx
                        color: selected ? Theme.activeBg : (navArea.containsMouse ? Theme.hoverBg : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            Label { text: modelData.icon; font.pixelSize: 14 }
                            Label {
                                Layout.fillWidth: true
                                text: modelData.label
                                color: parent.parent.selected ? Theme.textPrimary : Theme.textMuted
                                font.pixelSize: 14
                                font.bold: parent.parent.selected
                            }
                        }
                        MouseArea {
                            id: navArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeTab = modelData.idx
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.divider
                    Layout.topMargin: 8
                    Layout.bottomMargin: 8
                }

                // Nút Log Out đỏ chuẩn Discord
                Rectangle {
                    Layout.fillWidth: true
                    height: 34
                    radius: 6
                    color: logoutNavArea.containsMouse
                           ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                           : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        Label { text: "🚪"; font.pixelSize: 14 }
                        Label {
                            Layout.fillWidth: true
                            text: qsTr("Log Out")
                            color: Theme.danger
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: logoutNavArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.close()
                            root.logoutRequested()
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Label {
                    text: "Chatties v2.0 • Qt 6 Quick"
                    color: Theme.textMuted
                    font.pixelSize: 10
                    Layout.leftMargin: 8
                }
            }
        }

        // ════════════ CỘT PHẢI: NỘI DUNG TỪNG TAB ════════════
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Nút ESC góc trên phải kiểu Discord
            Column {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 18
                z: 10
                spacing: 4

                Rectangle {
                    width: 34; height: 34; radius: 17
                    border.color: Theme.textMuted
                    border.width: 1.5
                    color: escArea.containsMouse ? Theme.hoverBg : "transparent"

                    Label {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.textPrimary
                        font.pixelSize: 14
                    }
                    MouseArea {
                        id: escArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.close()
                    }
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "ESC"
                    color: Theme.textMuted
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            // ──────── TAB 0: MY PROFILE (Có Live Preview Card giống Discord) ────────
            ScrollView {
                id: profScroll
                anchors.fill: parent
                anchors.margins: 24
                anchors.rightMargin: 68
                visible: root.activeTab === 0
                clip: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                ColumnLayout {
                    width: profScroll.availableWidth
                    spacing: 16

                    Label {
                        text: qsTr("Profiles")
                        color: Theme.textPrimary
                        font.pixelSize: 20
                        font.bold: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 24

                        // Form chỉnh sửa bên trái
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 14

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Label {
                                    text: qsTr("DISPLAY NAME")
                                    color: Theme.textMuted
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: 6
                                    color: Theme.fieldBg
                                    border.color: dispInput.activeFocus ? Theme.accent : Theme.divider
                                    TextInput {
                                        id: dispInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.textPrimary
                                        font.pixelSize: 14
                                        text: root.draftDisplayName
                                        onTextChanged: root.draftDisplayName = text
                                        selectByMouse: true
                                        clip: true
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Label {
                                    text: qsTr("AVATAR")
                                    color: Theme.textMuted
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                RowLayout {
                                    spacing: 8
                                    Rectangle {
                                        height: 34
                                        width: chAvLbl.implicitWidth + 24
                                        radius: 6
                                        color: upAvArea.containsMouse ? Theme.accentHover : Theme.accent
                                        Label {
                                            id: chAvLbl
                                            anchors.centerIn: parent
                                            text: qsTr("Change Avatar")
                                            color: "#ffffff"
                                            font.pixelSize: 13
                                            font.bold: true
                                        }
                                        MouseArea {
                                            id: upAvArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.uploadAvatarFileRequested()
                                        }
                                    }

                                    Rectangle {
                                        height: 34
                                        width: preAvLbl.implicitWidth + 24
                                        radius: 6
                                        color: preAvArea.containsMouse ? Theme.hoverBg : Theme.surface
                                        border.color: Theme.divider
                                        Label {
                                            id: preAvLbl
                                            anchors.centerIn: parent
                                            text: qsTr("Choose Preset")
                                            color: Theme.textPrimary
                                            font.pixelSize: 13
                                        }
                                        MouseArea {
                                            id: preAvArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openPresetAvatarRequested()
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Label {
                                    text: qsTr("ABOUT ME")
                                    color: Theme.textMuted
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 96
                                    radius: 6
                                    color: Theme.fieldBg
                                    border.color: bioAreaEdit.activeFocus ? Theme.accent : Theme.divider
                                    clip: true

                                    TextArea {
                                        id: bioAreaEdit
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        wrapMode: TextEdit.Wrap
                                        color: Theme.textPrimary
                                        font.pixelSize: 13
                                        text: root.draftBio
                                        placeholderText: qsTr("Tell people a bit about yourself…")
                                        background: Item {}
                                        onTextChanged: root.draftBio = text
                                    }
                                }
                            }
                        }

                        // Thẻ Live Preview bên phải chuẩn Discord
                        ColumnLayout {
                            Layout.preferredWidth: 230
                            Layout.alignment: Qt.AlignTop
                            spacing: 6

                            Label {
                                text: qsTr("PREVIEW")
                                color: Theme.textMuted
                                font.pixelSize: 11
                                font.bold: true
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: previewCardBody.implicitHeight + 84
                                radius: 10
                                color: Theme.cardBg
                                clip: true

                                // Banner màu phía trên
                                Rectangle {
                                    width: parent.width
                                    height: 64
                                    color: Theme.avatarColorForName(root.draftDisplayName || root.username)
                                }

                                // Avatar đè lên ranh giới banner
                                Rectangle {
                                    x: 14; y: 30
                                    width: 68; height: 68; radius: 34
                                    color: Theme.cardBg
                                    AvatarItem {
                                        anchors.centerIn: parent
                                        size: 60
                                        avatarUrl: root.draftAvatarUrl
                                        displayName: root.draftDisplayName || root.username
                                        status: root.userStatus
                                        ringCutoutColor: Theme.cardBg
                                    }
                                }

                                ColumnLayout {
                                    id: previewCardBody
                                    anchors.top: parent.top
                                    anchors.topMargin: 104
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.margins: 14
                                    spacing: 6

                                    Label {
                                        Layout.fillWidth: true
                                        text: root.draftDisplayName || root.username || qsTr("User")
                                        color: Theme.textPrimary
                                        font.pixelSize: 16
                                        font.bold: true
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        text: "@" + root.username
                                        color: Theme.textMuted
                                        font.pixelSize: 12
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 1
                                        color: Theme.divider
                                        visible: root.draftBio.length > 0
                                    }
                                    Label {
                                        visible: root.draftBio.length > 0
                                        text: qsTr("ABOUT ME")
                                        color: Theme.textMuted
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                    Label {
                                        visible: root.draftBio.length > 0
                                        Layout.fillWidth: true
                                        text: root.draftBio
                                        color: Theme.textSecondary
                                        font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }

                    // Thanh lưu thay đổi kiểu Discord
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        visible: root.hasUnsavedProfile
                        height: 48
                        radius: 8
                        color: Theme.floatingBg
                        border.color: Theme.divider

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 10
                            spacing: 10

                            Label {
                                Layout.fillWidth: true
                                text: qsTr("Careful — you have unsaved changes!")
                                color: Theme.textPrimary
                                font.pixelSize: 13
                            }

                            Label {
                                text: qsTr("Reset")
                                color: Theme.textMuted
                                font.pixelSize: 13
                                font.underline: rstArea.containsMouse
                                MouseArea {
                                    id: rstArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.draftDisplayName = root.currentDisplayName
                                        root.draftBio = root.currentBio
                                        root.draftAvatarUrl = root.currentAvatarUrl
                                    }
                                }
                            }

                            Rectangle {
                                height: 32
                                width: svBtnLbl.implicitWidth + 22
                                radius: 6
                                color: Theme.success
                                Label {
                                    id: svBtnLbl
                                    anchors.centerIn: parent
                                    text: qsTr("Save Changes")
                                    color: "#ffffff"
                                    font.pixelSize: 13
                                    font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.saveProfileRequested(
                                        root.draftDisplayName.trim(),
                                        root.draftBio,
                                        root.draftAvatarUrl
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // ──────── TAB 1: APPEARANCE (Đổi màu nhấn, cỡ chữ, chế độ gọn) ────────
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                anchors.rightMargin: 68
                visible: root.activeTab === 1
                spacing: 18

                Label {
                    text: qsTr("Appearance")
                    color: Theme.textPrimary
                    font.pixelSize: 20
                    font.bold: true
                }

                ColumnLayout {
                    spacing: 8
                    Label {
                        text: qsTr("ACCENT COLOR")
                        color: Theme.textMuted
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Row {
                        spacing: 12
                        Repeater {
                            model: [
                                { name: "Blurple", hex: "#5865f2" },
                                { name: "Emerald", hex: "#23a55a" },
                                { name: "Fuchsia", hex: "#eb459e" },
                                { name: "Sky",     hex: "#00a8fc" },
                                { name: "Amber",   hex: "#f0b232" },
                                { name: "Crimson", hex: "#ed4245" }
                            ]
                            delegate: Rectangle {
                                width: 38; height: 38; radius: 19
                                color: modelData.hex
                                border.width: String(Theme.accent).toLowerCase() === modelData.hex ? 3 : 0
                                border.color: "#ffffff"

                                Label {
                                    anchors.centerIn: parent
                                    visible: String(Theme.accent).toLowerCase() === modelData.hex
                                    text: "✓"
                                    color: "#ffffff"
                                    font.bold: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Theme.accent = modelData.hex
                                }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

                ColumnLayout {
                    spacing: 8
                    Label {
                        text: qsTr("CHAT FONT SCALING")
                        color: Theme.textMuted
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Row {
                        spacing: 8
                        Repeater {
                            model: [13, 14, 15, 16]
                            delegate: Rectangle {
                                width: 64; height: 34; radius: 6
                                color: Theme.chatFontScale === modelData ? Theme.accent : Theme.surface
                                border.color: Theme.divider
                                Label {
                                    anchors.centerIn: parent
                                    text: modelData + "px"
                                    color: "#ffffff"
                                    font.pixelSize: 13
                                    font.bold: Theme.chatFontScale === modelData
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Theme.chatFontScale = modelData
                                }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            text: qsTr("Compact Message Display")
                            color: Theme.textPrimary
                            font.pixelSize: 15
                            font.bold: true
                        }
                        Label {
                            text: qsTr("Fit more messages on screen by reducing vertical padding.")
                            color: Theme.textMuted
                            font.pixelSize: 12
                        }
                    }
                    Switch {
                        checked: Theme.compactMessages
                        onToggled: Theme.compactMessages = checked
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // ──────── TAB 2: CONNECTION (Địa chỉ TCP & Media Server) ────────
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                anchors.rightMargin: 68
                visible: root.activeTab === 2
                spacing: 16

                Label {
                    text: qsTr("Server Connection")
                    color: Theme.textPrimary
                    font.pixelSize: 20
                    font.bold: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 48
                    radius: 8
                    color: Theme.surface
                    border.color: Theme.divider

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10
                        Rectangle {
                            width: 10; height: 10; radius: 5
                            color: chatClient.isConnected ? Theme.success : Theme.warning
                        }
                        Label {
                            Layout.fillWidth: true
                            text: chatClient.isConnected
                                  ? (qsTr("Connected to ") + chatClient.serverHost + ":" + chatClient.serverPort)
                                  : qsTr("Disconnected — attempting to reconnect…")
                            color: Theme.textPrimary
                            font.pixelSize: 13
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label { text: qsTr("SERVER HOST / IP"); color: Theme.textMuted; font.pixelSize: 11; font.bold: true }
                    Rectangle {
                        Layout.fillWidth: true; height: 38; radius: 6; color: Theme.fieldBg
                        TextInput {
                            id: cfgHostField
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary; font.pixelSize: 14
                            text: chatClient.serverHost
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Label { text: qsTr("TCP PORT"); color: Theme.textMuted; font.pixelSize: 11; font.bold: true }
                        Rectangle {
                            Layout.fillWidth: true; height: 38; radius: 6; color: Theme.fieldBg
                            TextInput {
                                id: cfgPortField
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textPrimary; font.pixelSize: 14
                                text: String(chatClient.serverPort)
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Label { text: qsTr("HTTP MEDIA PORT"); color: Theme.textMuted; font.pixelSize: 11; font.bold: true }
                        Rectangle {
                            Layout.fillWidth: true; height: 38; radius: 6; color: Theme.fieldBg
                            TextInput {
                                id: cfgMediaField
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.textPrimary; font.pixelSize: 14
                                text: String(chatClient.mediaPort)
                            }
                        }
                    }
                }

                Rectangle {
                    height: 38
                    width: applyConnLbl.implicitWidth + 28
                    radius: 6
                    color: applyConnArea.containsMouse ? Theme.accentHover : Theme.accent
                    Label {
                        id: applyConnLbl
                        anchors.centerIn: parent
                        text: qsTr("Save & Reconnect")
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.bold: true
                    }
                    MouseArea {
                        id: applyConnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            chatClient.setServerEndpoint(
                                cfgHostField.text,
                                parseInt(cfgPortField.text, 10) || 8080,
                                parseInt(cfgMediaField.text, 10) || 8081
                            )
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }
    }
}
