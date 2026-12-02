import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Rectangle {
    id: root
    Layout.fillWidth: true
    Layout.preferredHeight: 48
    color: Theme.background

    property bool   dmMode: false
    property bool   friendsViewActive: false
    property int    friendsTab: 0             // 0: Online, 1: All, 2: Pending, 3: Add Friend
    property int    pendingFriendsCount: 0

    property string channelName: ""
    property int    serverId: 0
    property var    dmOtherUser: ({})

    property bool   pinsOpen: false
    property int    pinsCount: 0
    property bool   memberSidebarVisible: true
    property alias  searchText: searchInput.text

    signal friendsTabSelected(int tab)
    signal togglePinsRequested()
    signal toggleMembersRequested()
    signal searchSubmitted(string query)
    signal searchChanged(string query)
    signal searchCleared()
    signal copyServerIdRequested()
    signal viewDmProfileRequested()

    // Đường kẻ đáy 1px
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.serverBar
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 12
        spacing: 10

        // ════════════ TRƯỜNG HỢP 1: FRIENDS HUB HEADER ════════════
        RowLayout {
            visible: root.dmMode && root.friendsViewActive
            Layout.fillWidth: true
            spacing: 8

            Label { text: "👥"; font.pixelSize: 17 }
            Label {
                text: qsTr("Friends")
                color: Theme.textPrimary
                font.pixelSize: 15
                font.bold: true
            }

            Rectangle { width: 1; height: 22; color: Theme.divider; Layout.leftMargin: 4; Layout.rightMargin: 4 }

            Repeater {
                model: [
                    { idx: 0, label: qsTr("Online"),  badge: 0 },
                    { idx: 1, label: qsTr("All"),     badge: 0 },
                    { idx: 2, label: qsTr("Pending"), badge: root.pendingFriendsCount }
                ]
                delegate: Rectangle {
                    readonly property bool active: root.friendsTab === modelData.idx
                    height: 28
                    width: tabRow.implicitWidth + 18
                    radius: 6
                    color: active ? Theme.activeBg : (fTabArea.containsMouse ? Theme.hoverBg : "transparent")

                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 6
                        Label {
                            text: modelData.label
                            color: parent.parent.active ? Theme.textPrimary : Theme.textMuted
                            font.pixelSize: 14
                            font.bold: parent.parent.active
                        }
                        Rectangle {
                            visible: modelData.badge > 0
                            anchors.verticalCenter: parent.verticalCenter
                            height: 16
                            width: Math.max(16, pBadge.implicitWidth + 8)
                            radius: 8
                            color: Theme.danger
                            Label {
                                id: pBadge
                                anchors.centerIn: parent
                                text: String(modelData.badge)
                                color: "#ffffff"
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    MouseArea {
                        id: fTabArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.friendsTabSelected(modelData.idx)
                    }
                }
            }

            // Nút xanh lá "Add Friend" đặc trưng của Discord
            Rectangle {
                height: 28
                width: addFrLbl.implicitWidth + 20
                radius: 6
                color: root.friendsTab === 3
                       ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.2)
                       : Theme.success

                Label {
                    id: addFrLbl
                    anchors.centerIn: parent
                    text: qsTr("Add Friend")
                    color: root.friendsTab === 3 ? Theme.success : "#ffffff"
                    font.pixelSize: 13
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.friendsTabSelected(3)
                }
            }

            Item { Layout.fillWidth: true }
        }

        // ════════════ TRƯỜNG HỢP 2: CHANNEL / DM CHAT HEADER ════════════
        RowLayout {
            visible: !(root.dmMode && root.friendsViewActive)
            Layout.fillWidth: true
            spacing: 8

            Label {
                text: root.dmMode ? "@" : "#"
                color: Theme.channelMuted
                font.pixelSize: 20
                font.bold: true
            }

            Label {
                text: {
                    if (root.dmMode) {
                        var dn = root.dmOtherUser ? (root.dmOtherUser.display_name || root.dmOtherUser.username || "") : ""
                        return dn.length > 0 ? dn : qsTr("Conversation")
                    }
                    return root.channelName.length > 0 ? root.channelName : qsTr("Select a channel")
                }
                color: Theme.textPrimary
                font.pixelSize: 15
                font.bold: true
                elide: Text.ElideRight
                Layout.maximumWidth: 260
            }

            // Pill xem hồ sơ khi đang chat DM
            Rectangle {
                visible: root.dmMode && root.dmOtherUser && root.dmOtherUser.username !== undefined
                height: 22
                width: dmHandleLbl.implicitWidth + 14
                radius: 11
                color: dmHandleArea.containsMouse ? Theme.hoverBg : Theme.surface

                Label {
                    id: dmHandleLbl
                    anchors.centerIn: parent
                    text: root.dmOtherUser && root.dmOtherUser.username ? ("@" + root.dmOtherUser.username) : ""
                    color: Theme.textMuted
                    font.pixelSize: 11
                }
                MouseArea {
                    id: dmHandleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.viewDmProfileRequested()
                    ToolTip.visible: containsMouse
                    ToolTip.delay: 250
                    ToolTip.text: qsTr("View User Profile")
                }
            }

            // Pill Server ID để mời bạn bè nhanh
            Rectangle {
                visible: !root.dmMode && root.serverId > 0
                height: 22
                width: inviteChipLbl.implicitWidth + 16
                radius: 11
                color: invChipArea.containsMouse ? Theme.accentSoft : Theme.surface
                border.color: invChipArea.containsMouse ? Theme.accent : Theme.divider

                Label {
                    id: inviteChipLbl
                    anchors.centerIn: parent
                    text: qsTr("Server ID: #") + root.serverId
                    color: invChipArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                    font.pixelSize: 11
                }
                MouseArea {
                    id: invChipArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyServerIdRequested()
                    ToolTip.visible: containsMouse
                    ToolTip.delay: 200
                    ToolTip.text: qsTr("Click to copy Server ID to invite friends")
                }
            }

            Item { Layout.fillWidth: true }

            // Nút Tin nhắn ghim (📌)
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 6
                color: (pinBtnArea.containsMouse || root.pinsOpen) ? Theme.hoverBg : "transparent"

                Label {
                    anchors.centerIn: parent
                    text: "📌"
                    font.pixelSize: 16
                    opacity: root.pinsOpen ? 1.0 : 0.8
                }
                Rectangle {
                    visible: root.pinsCount > 0
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 3
                    width: 8; height: 8; radius: 4
                    color: Theme.accent
                }
                MouseArea {
                    id: pinBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.togglePinsRequested()
                    ToolTip.visible: containsMouse
                    ToolTip.delay: 250
                    ToolTip.text: qsTr("Pinned Messages") + (root.pinsCount > 0 ? " (" + root.pinsCount + ")" : "")
                }
            }

            // Nút ẩn/hiện Danh sách thành viên (👥) — chỉ trong Server
            Rectangle {
                visible: !root.dmMode
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 6
                color: (memBtnArea.containsMouse || root.memberSidebarVisible) ? Theme.hoverBg : "transparent"

                Label {
                    anchors.centerIn: parent
                    text: "👥"
                    font.pixelSize: 16
                    opacity: root.memberSidebarVisible ? 1.0 : 0.65
                }
                MouseArea {
                    id: memBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleMembersRequested()
                    ToolTip.visible: containsMouse
                    ToolTip.delay: 250
                    ToolTip.text: root.memberSidebarVisible ? qsTr("Hide Member List") : qsTr("Show Member List")
                }
            }

            // Ô Tìm kiếm tin nhắn tự giãn rộng khi focus kiểu Discord
            Rectangle {
                id: searchBox
                Layout.preferredWidth: searchInput.activeFocus || searchInput.text.length > 0 ? 220 : 155
                Layout.preferredHeight: 28
                radius: 4
                color: Theme.fieldBg
                border.color: searchInput.activeFocus ? Theme.accent : "transparent"
                border.width: 1

                Behavior on Layout.preferredWidth {
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 4

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 13
                        selectByMouse: true
                        clip: true
                        onTextChanged: searchDebounce.restart()
                        onAccepted: root.searchSubmitted(text)

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0 && !searchInput.preeditText
                            text: qsTr("Search")
                            color: Theme.textMuted
                            font.pixelSize: 13
                        }
                    }

                    Timer {
                        id: searchDebounce
                        interval: 320
                        onTriggered: root.searchChanged(searchInput.text)
                    }

                    Label {
                        text: searchInput.text.length > 0 ? "✕" : "🔍"
                        color: Theme.textMuted
                        font.pixelSize: 12
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            enabled: searchInput.text.length > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                searchInput.text = ""
                                root.searchCleared()
                            }
                        }
                    }
                }
            }
        }
    }
}
