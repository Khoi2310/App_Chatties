import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Rectangle {
    id: root
    Layout.fillHeight: true
    Layout.preferredWidth: 240
    color: Theme.surface

    property bool   dmMode: false
    property bool   friendsViewActive: false
    property string serverName: ""
    property int    serverId: 0
    property bool   isServerOwner: false
    property var    channels: []
    property int    currentChannelId: 0
    property var    unreadMap: ({})
    property var    dms: []
    property int    pendingFriendsCount: 0

    // Thông tin user hiện tại cho thanh User Bar dưới đáy
    property int    userId: 0
    property string username: ""
    property string displayName: ""
    property string avatarUrl: ""
    property string userStatus: "online"

    property bool   channelsCollapsed: false
    property string dmFilterText: ""

    signal channelSelected(int channelId)
    signal addChannelRequested()
    signal renameChannelRequested(int channelId, string currentName)
    signal deleteChannelRequested(int channelId, string channelName)
    signal copyServerIdRequested()
    signal renameServerRequested()
    signal manageEmojisRequested()
    signal leaveServerRequested()
    signal deleteServerRequested()

    signal friendsHubRequested()
    signal addFriendTabRequested()
    signal dmSelected(var dmObj)

    signal statusSelected(string newStatus)
    signal openSettingsRequested()
    signal logoutRequested()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ═══════════════════════════════════════════════════════════
        // 1. HEADER TRÊN CÙNG (48px) — Tên Server hoặc Ô lọc DM
        // ═══════════════════════════════════════════════════════════
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            color: (!root.dmMode && srvHeaderArea.containsMouse) ? Theme.hoverBg : Theme.surface

            // Đường kẻ mảnh dưới header
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.serverBar
            }

            // Chế độ Server: Tên Server + mũi tên menu
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                visible: !root.dmMode
                spacing: 8

                Label {
                    Layout.fillWidth: true
                    text: root.serverName
                    color: Theme.textPrimary
                    font.pixelSize: 15
                    font.bold: true
                    elide: Text.ElideRight
                }
                Label {
                    text: serverDropdown.opened ? "✕" : "⌄"
                    color: Theme.textPrimary
                    font.pixelSize: serverDropdown.opened ? 13 : 16
                    font.bold: true
                }
            }

            MouseArea {
                id: srvHeaderArea
                anchors.fill: parent
                visible: !root.dmMode && root.serverId !== 0
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: serverDropdown.open()
            }

            // Menu thả xuống của Server kiểu Discord
            Popup {
                id: serverDropdown
                x: 10
                y: 54
                width: 220
                padding: 6
                modal: false
                background: Rectangle {
                    color: Theme.floatingBg
                    radius: 8
                    border.color: Theme.divider
                }
                contentItem: ColumnLayout {
                    spacing: 2

                    component DropItem: Rectangle {
                        property string itemText: ""
                        property string itemIcon: ""
                        property color  textColor: Theme.textSecondary
                        property color  hoverColor: Theme.accent
                        signal triggered()

                        Layout.fillWidth: true
                        height: 32
                        radius: 4
                        color: dArea.containsMouse ? hoverColor : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            Label {
                                Layout.fillWidth: true
                                text: parent.parent.itemText
                                color: dArea.containsMouse ? "#ffffff" : parent.parent.textColor
                                font.pixelSize: 13
                                font.bold: dArea.containsMouse
                                elide: Text.ElideRight
                            }
                            Label {
                                text: parent.parent.itemIcon
                                font.pixelSize: 14
                                color: dArea.containsMouse ? "#ffffff" : parent.parent.textColor
                            }
                        }
                        MouseArea {
                            id: dArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                serverDropdown.close()
                                parent.triggered()
                            }
                        }
                    }

                    DropItem {
                        itemText: qsTr("Invite People (ID #") + root.serverId + ")"
                        itemIcon: "🔗"
                        textColor: Theme.accent
                        onTriggered: root.copyServerIdRequested()
                    }
                    DropItem {
                        itemText: qsTr("Create Channel")
                        itemIcon: "➕"
                        onTriggered: root.addChannelRequested()
                    }
                    DropItem {
                        itemText: qsTr("Custom Emojis")
                        itemIcon: "😀"
                        onTriggered: root.manageEmojisRequested()
                    }
                    DropItem {
                        visible: root.isServerOwner
                        itemText: qsTr("Rename Server")
                        itemIcon: "✏️"
                        onTriggered: root.renameServerRequested()
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.divider
                        visible: root.isServerOwner || root.serverId > 1
                    }
                    DropItem {
                        visible: !root.isServerOwner && root.serverId > 1
                        itemText: qsTr("Leave Server")
                        itemIcon: "🚪"
                        textColor: Theme.danger
                        hoverColor: Theme.danger
                        onTriggered: root.leaveServerRequested()
                    }
                    DropItem {
                        visible: root.isServerOwner
                        itemText: qsTr("Delete Server")
                        itemIcon: "🗑️"
                        textColor: Theme.danger
                        hoverColor: Theme.danger
                        onTriggered: root.deleteServerRequested()
                    }
                }
            }

            // Chế độ DM: Ô tìm nhanh cuộc trò chuyện
            Rectangle {
                visible: root.dmMode
                anchors.fill: parent
                anchors.margins: 10
                radius: 4
                color: Theme.fieldBg

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6
                    Label { text: "🔍"; font.pixelSize: 12; opacity: 0.7 }
                    TextInput {
                        id: dmSearchInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 13
                        clip: true
                        onTextChanged: root.dmFilterText = text

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: dmSearchInput.text.length === 0
                            text: qsTr("Find a conversation")
                            color: Theme.textMuted
                            font.pixelSize: 12
                        }
                    }
                    Label {
                        visible: dmSearchInput.text.length > 0
                        text: "✕"
                        color: Theme.textMuted
                        font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dmSearchInput.text = ""
                        }
                    }
                }
            }
        }

        // ═══════════════════════════════════════════════════════════
        // 2A. NỘI DUNG SERVER: DANH SÁCH TEXT CHANNELS
        // ═══════════════════════════════════════════════════════════
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.dmMode
            spacing: 2

            // Nhóm "TEXT CHANNELS" thu gọn được + nút "+"
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                Layout.topMargin: 8

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 4

                    Label {
                        text: root.channelsCollapsed ? "▸" : "▾"
                        color: catArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                        font.pixelSize: 11
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("TEXT CHANNELS")
                        color: catArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                        font.pixelSize: 11
                        font.bold: true
                        font.letterSpacing: 0.5
                    }
                    Label {
                        text: "+"
                        color: addChBtnArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                        font.pixelSize: 18
                        font.bold: true

                        MouseArea {
                            id: addChBtnArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.addChannelRequested()
                            ToolTip.visible: containsMouse
                            ToolTip.delay: 250
                            ToolTip.text: qsTr("Create Channel")
                        }
                    }
                }

                MouseArea {
                    id: catArea
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 32
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.channelsCollapsed = !root.channelsCollapsed
                }
            }

            ListView {
                id: chanList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.channels

                delegate: Item {
                    id: chDelegate
                    width: chanList.width
                    readonly property bool isCurrent: modelData.id === root.currentChannelId
                    readonly property var  unreadObj: root.unreadMap[modelData.id]
                    readonly property bool hasUnread: unreadObj !== undefined && !isCurrent
                                                      && (unreadObj.unread > 0 || unreadObj.mentions > 0)
                    readonly property int  mentionCnt: (unreadObj && unreadObj.mentions) ? unreadObj.mentions : 0

                    visible: !root.channelsCollapsed || isCurrent || hasUnread
                    height: visible ? 34 : 0

                    // Chấm trắng bán nguyệt bên trái khi có tin chưa đọc
                    Rectangle {
                        visible: chDelegate.hasUnread
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4; height: 8; radius: 2
                        color: "#ffffff"
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        radius: 6
                        color: chDelegate.isCurrent
                               ? Theme.activeBg
                               : (chArea.containsMouse ? Theme.hoverBg : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 6

                            Label {
                                text: "#"
                                color: chDelegate.isCurrent || chDelegate.hasUnread
                                       ? Theme.textPrimary : Theme.channelMuted
                                font.pixelSize: 18
                                font.bold: true
                            }

                            Label {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: chDelegate.isCurrent
                                       ? "#ffffff"
                                       : (chDelegate.hasUnread
                                          ? Theme.channelUnread
                                          : (chArea.containsMouse ? Theme.textSecondary : Theme.textMuted))
                                font.pixelSize: 14
                                font.bold: chDelegate.hasUnread || chDelegate.isCurrent
                                elide: Text.ElideRight
                            }

                            // Badge số mention đỏ
                            Rectangle {
                                visible: chDelegate.mentionCnt > 0 && !chDelegate.isCurrent
                                height: 16
                                width: Math.max(16, chMentionText.implicitWidth + 8)
                                radius: 8
                                color: Theme.danger
                                Label {
                                    id: chMentionText
                                    anchors.centerIn: parent
                                    text: String(chDelegate.mentionCnt)
                                    color: "#ffffff"
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }

                        MouseArea {
                            id: chArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) {
                                    chCtxMenu.popup()
                                } else {
                                    root.channelSelected(modelData.id)
                                }
                            }

                            Menu {
                                id: chCtxMenu
                                MenuItem {
                                    text: qsTr("Copy Channel Name")
                                    onTriggered: chatClient.copyToClipboard("#" + modelData.name)
                                }
                                MenuItem {
                                    text: qsTr("Rename Channel")
                                    visible: root.isServerOwner
                                    height: visible ? implicitHeight : 0
                                    onTriggered: root.renameChannelRequested(modelData.id, modelData.name)
                                }
                                MenuItem {
                                    text: qsTr("Delete Channel")
                                    visible: root.isServerOwner
                                    height: visible ? implicitHeight : 0
                                    onTriggered: root.deleteChannelRequested(modelData.id, modelData.name)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ═══════════════════════════════════════════════════════════
        // 2B. NỘI DUNG DM: NÚT FRIENDS + DANH SÁCH TRÒ CHUYỆN RIÊNG
        // ═══════════════════════════════════════════════════════════
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.dmMode
            spacing: 4

            // Nút "Friends" chuẩn Discord ở đầu cột DM
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                Layout.topMargin: 8
                height: 40
                radius: 6
                color: root.friendsViewActive
                       ? Theme.activeBg
                       : (friendsBtnArea.containsMouse ? Theme.hoverBg : "transparent")

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 10

                    Label {
                        text: "👥"
                        font.pixelSize: 16
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Friends")
                        color: root.friendsViewActive || friendsBtnArea.containsMouse
                               ? Theme.textPrimary : Theme.textMuted
                        font.pixelSize: 15
                        font.bold: root.friendsViewActive
                    }
                    Rectangle {
                        visible: root.pendingFriendsCount > 0
                        height: 18
                        width: Math.max(18, frBadgeLbl.implicitWidth + 8)
                        radius: 9
                        color: Theme.danger
                        Label {
                            id: frBadgeLbl
                            anchors.centerIn: parent
                            text: String(root.pendingFriendsCount)
                            color: "#ffffff"
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }
                }

                MouseArea {
                    id: friendsBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.friendsHubRequested()
                }
            }

            // Tiêu đề DIRECT MESSAGES + nút "+"
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 14
                Layout.topMargin: 10
                Layout.bottomMargin: 2

                Label {
                    Layout.fillWidth: true
                    text: qsTr("DIRECT MESSAGES")
                    color: Theme.textMuted
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 0.5
                }
                Label {
                    text: "+"
                    color: newDmArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                    font.pixelSize: 18
                    font.bold: true
                    MouseArea {
                        id: newDmArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.addFriendTabRequested()
                        ToolTip.visible: containsMouse
                        ToolTip.delay: 250
                        ToolTip.text: qsTr("Create DM / Add Friend")
                    }
                }
            }

            ListView {
                id: dmListView
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: {
                    var q = root.dmFilterText.trim().toLowerCase()
                    if (q.length === 0) return root.dms
                    var filtered = []
                    for (var i = 0; i < root.dms.length; ++i) {
                        var d = root.dms[i]
                        var dn = String(d.display_name || "").toLowerCase()
                        var un = String(d.username || "").toLowerCase()
                        if (dn.indexOf(q) >= 0 || un.indexOf(q) >= 0)
                            filtered.push(d)
                    }
                    return filtered
                }

                delegate: Rectangle {
                    id: dmDelegate
                    width: dmListView.width - 16
                    x: 8
                    height: 44
                    radius: 6
                    readonly property bool isActive: !root.friendsViewActive
                                                     && modelData.channel_id === root.currentChannelId
                    readonly property var  unreadObj: root.unreadMap[modelData.channel_id]
                    readonly property bool hasUnread: unreadObj !== undefined && !isActive
                                                      && (unreadObj.unread > 0 || unreadObj.mentions > 0)

                    color: isActive ? Theme.activeBg
                                    : (dmRowMouse.containsMouse ? Theme.hoverBg : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10

                        AvatarItem {
                            size: 32
                            avatarUrl: modelData.avatar_url || ""
                            displayName: (modelData.display_name && modelData.display_name.length > 0)
                                         ? modelData.display_name : modelData.username
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: (modelData.display_name && modelData.display_name.length > 0)
                                      ? modelData.display_name : modelData.username
                                color: (dmDelegate.isActive || dmDelegate.hasUnread || dmRowMouse.containsMouse)
                                       ? Theme.textPrimary : Theme.textMuted
                                font.pixelSize: 14
                                font.bold: dmDelegate.hasUnread || dmDelegate.isActive
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                text: "@" + modelData.username
                                color: Theme.textMuted
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            visible: dmDelegate.hasUnread
                            height: 16
                            width: 16
                            radius: 8
                            color: Theme.danger
                            Label {
                                anchors.centerIn: parent
                                text: dmDelegate.unreadObj
                                      ? String(Math.max(1, dmDelegate.unreadObj.unread || dmDelegate.unreadObj.mentions || 1))
                                      : "!"
                                color: "#ffffff"
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    MouseArea {
                        id: dmRowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dmSelected(modelData)
                    }
                }
            }
        }

        // ═══════════════════════════════════════════════════════════
        // 3. USER CONTROL BAR DƯỚI ĐÁY (54px) — Chuẩn Discord
        // ═══════════════════════════════════════════════════════════
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            color: Theme.surfaceAlt

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.serverBar
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 4

                // Khối Avatar + Tên + Trạng thái (click để đổi trạng thái Online/Idle/DND/Invisible)
                Rectangle {
                    id: userCardBtn
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 6
                    color: userCardArea.containsMouse || statusPopup.opened ? Theme.hoverBg : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 6
                        spacing: 8

                        AvatarItem {
                            size: 32
                            avatarUrl: root.avatarUrl
                            displayName: root.displayName || root.username
                            status: root.userStatus || "online"
                            ringCutoutColor: Theme.surfaceAlt
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: root.displayName || root.username || qsTr("User")
                                color: Theme.textPrimary
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                text: userCardArea.containsMouse && root.username.length > 0
                                      ? "@" + root.username
                                      : Theme.statusLabel(root.userStatus)
                                color: Theme.textMuted
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: userCardArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: statusPopup.open()
                    }

                    // Menu đổi trạng thái kiểu Discord nổi ngay phía trên thanh User Bar
                    Popup {
                        id: statusPopup
                        x: 0
                        y: -height - 8
                        width: 224
                        padding: 8
                        modal: false
                        background: Rectangle {
                            color: Theme.floatingBg
                            radius: 8
                            border.color: Theme.divider
                        }
                        contentItem: ColumnLayout {
                            spacing: 2

                            Label {
                                text: qsTr("SET STATUS")
                                color: Theme.textMuted
                                font.pixelSize: 10
                                font.bold: true
                                Layout.leftMargin: 8
                                Layout.bottomMargin: 2
                            }

                            Repeater {
                                model: [
                                    { key: "online",    label: qsTr("Online"),         sub: "" },
                                    { key: "idle",      label: qsTr("Idle"),           sub: "" },
                                    { key: "dnd",       label: qsTr("Do Not Disturb"), sub: qsTr("Mute notifications") },
                                    { key: "invisible", label: qsTr("Invisible"),      sub: qsTr("Appear offline") }
                                ]

                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    height: modelData.sub.length > 0 ? 40 : 32
                                    radius: 4
                                    color: stArea.containsMouse ? Theme.accent : "transparent"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 10

                                        Rectangle {
                                            width: 10; height: 10; radius: 5
                                            color: stArea.containsMouse
                                                   ? "#ffffff" : Theme.statusColor(modelData.key)
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Label {
                                                text: modelData.label
                                                color: stArea.containsMouse ? "#ffffff" : Theme.textPrimary
                                                font.pixelSize: 13
                                                font.bold: root.userStatus === modelData.key
                                            }
                                            Label {
                                                visible: modelData.sub.length > 0
                                                text: modelData.sub
                                                color: stArea.containsMouse ? "#e0e3ff" : Theme.textMuted
                                                font.pixelSize: 10
                                            }
                                        }

                                        Label {
                                            visible: root.userStatus === modelData.key
                                            text: "✓"
                                            color: stArea.containsMouse ? "#ffffff" : Theme.accent
                                            font.bold: true
                                        }
                                    }

                                    MouseArea {
                                        id: stArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            statusPopup.close()
                                            root.statusSelected(modelData.key)
                                        }
                                    }
                                }
                            }

                            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider; Layout.topMargin: 4; Layout.bottomMargin: 4 }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 30
                                radius: 4
                                color: copyUnArea.containsMouse ? Theme.hoverBg : "transparent"
                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    text: qsTr("Copy @") + root.username
                                    color: Theme.textSecondary
                                    font.pixelSize: 12
                                }
                                MouseArea {
                                    id: copyUnArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        statusPopup.close()
                                        chatClient.copyToClipboard(root.username)
                                    }
                                }
                            }
                        }
                    }
                }

                // Nút Cài đặt (User Settings ⚙️)
                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 6
                    color: gearBtnArea.containsMouse ? Theme.hoverBg : "transparent"

                    Label {
                        anchors.centerIn: parent
                        text: "⚙️"
                        font.pixelSize: 16
                    }
                    MouseArea {
                        id: gearBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openSettingsRequested()
                        ToolTip.visible: containsMouse
                        ToolTip.delay: 250
                        ToolTip.text: qsTr("User Settings")
                    }
                }
            }
        }
    }
}
