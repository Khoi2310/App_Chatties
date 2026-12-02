import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Item {
    id: root

    // Dữ liệu truyền từ Main.qml
    property var servers: []
    property int userId: 0

    // Trạng thái điều hướng
    property int  currentServerIndex: 0
    property int  currentChannelId: 0
    property bool dmMode: false
    property bool friendsViewActive: false
    property int  friendsTab: 0
    property bool memberSidebarVisible: true

    // Thông tin tài khoản hiện tại
    property string currentUsername: ""
    property string currentUserDisplayName: ""
    property string currentUserAvatar: ""
    property string currentUserBio: ""
    property string currentUserStatus: "online"
    property bool   avatarUploadPending: false

    // Dữ liệu kênh, chưa đọc, bạn bè, DM, thành viên
    property var  unreadMap: ({})
    property var  friends: []
    property var  dms: []
    property var  dmOtherUser: ({})
    property var  onlineMembers: []
    property var  serverMembers: []
    property bool channelHasMoreHistory: false

    // Tìm kiếm & Ghim
    property bool   searchOpen: false
    property var    searchResultList: []
    property string searchQueryStr: ""
    property bool   pinsOpen: false
    property var    pinsList: []
    property var    pinnedIds: ({})
    property int    pendingJumpId: 0
    property int    highlightedMsgId: 0

    // Emoji, GIF, Đính kèm, Reply/Edit, Forward
    property var    customEmojis: []
    property var    emojiMap: ({})
    property string emojiUploadPath: ""
    property var    gifResults: []
    property var    pendingAttachments: []
    property int    replyingToId: 0
    property string replyingToName: ""
    property int    editingId: 0
    property int    forwardMsgId: 0
    property string forwardFilter: ""

    // Typing state: { userId: { name: "...", expiresAt: ms } }
    property var typingMap: ({})
    property var activeTypingNames: []

    // Hồ sơ người dùng khác (User Profile Popover)
    property int    profileTargetUserId: 0
    property string profileTargetUsername: ""
    property string profileTargetDisplayName: ""
    property string profileTargetAvatar: ""
    property string profileTargetBio: ""
    property string profileTargetStatus: ""

    // Xác nhận xóa / rời / đổi tên
    property int    confirmMode: 0        // 0: delete server, 1: delete channel, 2: leave server
    property int    confirmTargetId: 0
    property string confirmTargetName: ""
    property int    renameMode: 0         // 0: server, 1: channel
    property int    renameTargetId: 0

    // Toast thông báo nhanh
    property string toastText: ""
    property bool   toastIsError: false

    function showToast(msg, isErr) {
        root.toastText = msg
        root.toastIsError = (isErr === true)
        toastTimer.restart()
    }

    Timer {
        id: toastTimer
        interval: 3200
        onTriggered: root.toastText = ""
    }

    // ── Computed properties ──
    readonly property var currentServerObj:
        (root.servers.length > root.currentServerIndex && root.currentServerIndex >= 0)
        ? root.servers[root.currentServerIndex] : null

    readonly property int currentServerId:
        currentServerObj ? currentServerObj.id : 0

    readonly property string currentServerName:
        currentServerObj ? currentServerObj.name : ""

    readonly property int currentOwnerId:
        (currentServerObj && currentServerObj.owner_id !== undefined)
        ? currentServerObj.owner_id : 0

    readonly property bool isServerOwner:
        currentOwnerId !== 0 && currentOwnerId === root.userId

    readonly property var currentChannels:
        (currentServerObj && currentServerObj.channels) ? currentServerObj.channels : []

    readonly property string currentChannelName: {
        if (root.dmMode) {
            if (!root.dmOtherUser) return ""
            return (root.dmOtherUser.display_name && root.dmOtherUser.display_name.length > 0)
                   ? root.dmOtherUser.display_name : (root.dmOtherUser.username || "")
        }
        for (var i = 0; i < root.currentChannels.length; ++i) {
            if (root.currentChannels[i].id === root.currentChannelId)
                return root.currentChannels[i].name
        }
        return ""
    }

    readonly property int pendingFriendsCount: {
        var c = 0
        for (var i = 0; i < root.friends.length; ++i) {
            if (root.friends[i].status === "pending" && root.friends[i].incoming === true)
                c++
        }
        return c
    }

    readonly property int dmNotificationCount: {
        var total = root.pendingFriendsCount
        for (var i = 0; i < root.dms.length; ++i) {
            var u = root.unreadMap[root.dms[i].channel_id]
            if (u && (u.unread > 0 || u.mentions > 0))
                total += Math.max(1, u.mentions || u.unread)
        }
        return total
    }

    readonly property var forwardTargetList: {
        var q = root.forwardFilter.trim().toLowerCase()
        var out = []
        for (var i = 0; i < root.servers.length; i++) {
            var s = root.servers[i]
            for (var j = 0; j < s.channels.length; j++) {
                var lbl = s.name + "  •  # " + s.channels[j].name
                if (q.length === 0 || lbl.toLowerCase().indexOf(q) >= 0)
                    out.push({ channel_id: s.channels[j].id, label: lbl, isDm: false })
            }
        }
        for (var k = 0; k < root.dms.length; k++) {
            var d = root.dms[k]
            var dlbl = "@ " + ((d.display_name && d.display_name.length > 0) ? d.display_name : d.username)
            if (q.length === 0 || dlbl.toLowerCase().indexOf(q) >= 0)
                out.push({ channel_id: d.channel_id, label: dlbl, isDm: true })
        }
        return out
    }

    // Emoji chuẩn cho bảng thả Reaction nhanh
    readonly property var quickEmojiGrid: [
        "👍","👎","❤️","🔥","😂","🤣","😍","🥳","😮","😢",
        "😡","🤔","👀","🙏","👏","💯","✨","🎉","✅","❌",
        "🚀","💎","👑","💀","🫡","🤝","🫶","⚡","🌟","💬"
    ]

    // ── Đổi server → nạp custom emoji + thành viên + online ──
    onCurrentServerIdChanged: {
        root.emojiMap = ({})
        root.customEmojis = []
        root.serverMembers = []
        root.onlineMembers = []
        if (root.currentServerId !== 0) {
            chatClient.fetchCustomEmojis(root.currentServerId)
            chatClient.requestMembers(root.currentServerId)
            chatClient.requestPresence(root.currentServerId)
        }
    }

    // Poll trạng thái online mỗi 5s
    Timer {
        interval: 5000
        running: root.visible && root.currentServerId !== 0 && !root.dmMode
        repeat: true
        onTriggered: chatClient.requestPresence(root.currentServerId)
    }

    // Dọn typing indicator hết hạn (4s)
    Timer {
        interval: 1000
        running: root.visible
        repeat: true
        onTriggered: root.refreshTypingNames()
    }

    function refreshTypingNames() {
        var now = Date.now()
        var nextMap = ({})
        var names = []
        for (var uid in root.typingMap) {
            if (root.typingMap.hasOwnProperty(uid)) {
                var entry = root.typingMap[uid]
                if (entry.channelId === root.currentChannelId && entry.expiresAt > now) {
                    nextMap[uid] = entry
                    names.push(entry.name)
                }
            }
        }
        root.typingMap = nextMap
        root.activeTypingNames = names
    }

    Timer {
        id: highlightClearTimer
        interval: 2200
        onTriggered: root.highlightedMsgId = 0
    }

    // ── Điều hướng Server / Channel / DM / Friends ──
    function selectChannel(id) {
        if (id === 0) return
        root.friendsViewActive = false
        root.currentChannelId = id
        root.searchOpen = false
        root.pinsOpen = false
        root.typingMap = ({})
        root.activeTypingNames = []
        chatClient.selectChannel(id)
        root.clearUnreadLocal(id)
    }

    function selectServer(idx) {
        if (idx < 0 || idx >= root.servers.length) return
        root.dmMode = false
        root.friendsViewActive = false
        root.currentServerIndex = idx
        root.currentChannelId = 0
        var chans = root.servers[idx].channels
        if (chans && chans.length > 0) {
            root.selectChannel(chans[0].id)
        } else {
            messageModel.clear()
        }
    }

    function enterFriendsHub(tabIdx) {
        root.dmMode = true
        root.friendsViewActive = true
        root.friendsTab = (tabIdx !== undefined) ? tabIdx : 0
        root.searchOpen = false
        root.pinsOpen = false
        chatClient.requestFriends()
        chatClient.requestDmList()
    }

    function clearUnreadLocal(id) {
        if (root.unreadMap[id] !== undefined) {
            var m = Object.assign({}, root.unreadMap)
            delete m[id]
            root.unreadMap = m
        }
    }

    function jumpToMessage(channelId, messageId) {
        root.searchOpen = false
        root.pinsOpen = false
        if (channelId !== 0 && channelId !== root.currentChannelId) {
            root.pendingJumpId = messageId
            root.selectChannel(channelId)
        } else {
            root.scrollToMessage(messageId)
        }
    }

    function scrollToMessage(messageId) {
        var idx = messageModel.indexOfMessage(messageId)
        if (idx >= 0) {
            msgListView.pinToBottom = false
            msgListView.positionViewAtIndex(idx, ListView.Center)
            root.highlightedMsgId = messageId
            highlightClearTimer.restart()
        } else {
            root.showToast(qsTr("That message is older than the loaded history."), false)
        }
    }

    function runSearch(q) {
        var text = String(q || "").trim()
        if (text.length < 2) {
            root.searchOpen = false
            return
        }
        root.pinsOpen = false
        root.searchOpen = true
        if (root.dmMode)
            chatClient.searchMessages(text, "channel", root.currentChannelId, 0)
        else
            chatClient.searchMessages(text, "server", root.currentServerId, 0)
    }

    function handleSendMessage(rawContent) {
        var t = String(rawContent || "").trim()
        if (root.editingId !== 0) {
            if (t.length === 0) return
            chatClient.editMessage(root.editingId, t)
            root.editingId = 0
            composer.messageText = ""
            return
        }
        if (t.length === 0 && root.pendingAttachments.length === 0) return
        chatClient.sendMessage(t, root.replyingToId, root.pendingAttachments)
        root.replyingToId = 0
        root.replyingToName = ""
        root.pendingAttachments = []
        composer.messageText = ""
    }

    function showUserProfile(uid, uname, avUrl, dName, bioText, stText) {
        if (uid === root.userId) {
            settingsModal.openModal()
            return
        }
        root.profileTargetUserId = uid
        root.profileTargetUsername = uname || ""
        root.profileTargetDisplayName = dName || uname || ""
        root.profileTargetAvatar = avUrl || ""
        root.profileTargetBio = bioText || ""
        root.profileTargetStatus = stText || ""
        if (uid > 0) chatClient.requestUserProfile(uid)
        profilePopup.open()
    }

    onVisibleChanged: {
        if (!visible) {
            root.currentServerIndex = 0
            root.currentChannelId = 0
            root.dmMode = false
            root.friendsViewActive = false
            root.replyingToId = 0
            root.replyingToName = ""
            root.editingId = 0
            root.pendingAttachments = []
        }
    }

    onServersChanged: {
        if (root.dmMode) return
        if (root.servers.length === 0) {
            root.currentChannelId = 0
            return
        }
        if (root.currentServerIndex >= root.servers.length)
            root.currentServerIndex = 0
        var chans = root.servers[root.currentServerIndex].channels
        var found = false
        for (var i = 0; i < chans.length; ++i) {
            if (chans[i].id === root.currentChannelId) found = true
        }
        if (!found) {
            if (chans.length > 0) root.selectChannel(chans[0].id)
            else { root.currentChannelId = 0; messageModel.clear() }
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    // BỐ CỤC 4 CỘT CHUẨN DISCORD DESKTOP
    // ═══════════════════════════════════════════════════════════════════════
    RowLayout {
        anchors.fill: parent
        spacing: 0

        // CỘT 1: Thanh Server bên trái (72px)
        ServerRail {
            servers: root.servers
            currentServerIndex: root.currentServerIndex
            dmMode: root.dmMode
            userId: root.userId
            unreadMap: root.unreadMap
            dmNotificationCount: root.dmNotificationCount

            onHomeClicked: root.enterFriendsHub(0)
            onServerSelected: (idx) => root.selectServer(idx)
            onAddServerRequested: addServerDialog.openDialog()
            onCopyServerIdRequested: (sid, sname) => {
                chatClient.copyToClipboard(String(sid))
                root.showToast(qsTr("Copied Invite Server ID #") + sid + " (" + sname + ")", false)
            }
            onCreateChannelRequested: addChannelDialog.open()
            onRenameServerRequested: (sid, curName) => {
                root.renameMode = 0
                root.renameTargetId = sid
                renameField.text = curName
                renameDialog.open()
            }
            onLeaveServerRequested: (sid, sname) => {
                root.confirmMode = 2
                root.confirmTargetId = sid
                root.confirmTargetName = sname
                confirmActionDialog.open()
            }
            onDeleteServerRequested: (sid, sname) => {
                root.confirmMode = 0
                root.confirmTargetId = sid
                root.confirmTargetName = sname
                confirmActionDialog.open()
            }
        }

        // CỘT 2: Danh sách Kênh / DM + Thanh User Control Bar dưới đáy (240px)
        ChannelSidebar {
            dmMode: root.dmMode
            friendsViewActive: root.friendsViewActive
            serverName: root.currentServerName
            serverId: root.currentServerId
            isServerOwner: root.isServerOwner
            channels: root.currentChannels
            currentChannelId: root.currentChannelId
            unreadMap: root.unreadMap
            dms: root.dms
            pendingFriendsCount: root.pendingFriendsCount

            userId: root.userId
            username: root.currentUsername
            displayName: root.currentUserDisplayName
            avatarUrl: root.currentUserAvatar
            userStatus: root.currentUserStatus

            onChannelSelected: (cid) => root.selectChannel(cid)
            onAddChannelRequested: addChannelDialog.open()
            onRenameChannelRequested: (cid, cname) => {
                root.renameMode = 1
                root.renameTargetId = cid
                renameField.text = cname
                renameDialog.open()
            }
            onDeleteChannelRequested: (cid, cname) => {
                root.confirmMode = 1
                root.confirmTargetId = cid
                root.confirmTargetName = cname
                confirmActionDialog.open()
            }
            onCopyServerIdRequested: {
                chatClient.copyToClipboard(String(root.currentServerId))
                root.showToast(qsTr("Copied Invite Server ID #") + root.currentServerId + qsTr(" — share it with friends!"), false)
            }
            onRenameServerRequested: {
                root.renameMode = 0
                root.renameTargetId = root.currentServerId
                renameField.text = root.currentServerName
                renameDialog.open()
            }
            onManageEmojisRequested: composer.openEmojiTab(1)
            onLeaveServerRequested: {
                root.confirmMode = 2
                root.confirmTargetId = root.currentServerId
                root.confirmTargetName = root.currentServerName
                confirmActionDialog.open()
            }
            onDeleteServerRequested: {
                root.confirmMode = 0
                root.confirmTargetId = root.currentServerId
                root.confirmTargetName = root.currentServerName
                confirmActionDialog.open()
            }

            onFriendsHubRequested: root.enterFriendsHub(0)
            onAddFriendTabRequested: root.enterFriendsHub(3)
            onDmSelected: (dmObj) => {
                root.dmOtherUser = dmObj
                root.selectChannel(dmObj.channel_id)
            }

            onStatusSelected: (st) => {
                root.currentUserStatus = st
                chatClient.updateStatus(st)
            }
            onOpenSettingsRequested: settingsModal.openModal()
            onLogoutRequested: chatClient.logout()
        }

        // CỘT 3 + 4: Header trên cùng + Khung Trung tâm (Chat hoặc Friends Hub) + Cột Thành viên
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Thanh Header 48px
            ChatHeaderBar {
                id: topHeader
                dmMode: root.dmMode
                friendsViewActive: root.friendsViewActive
                friendsTab: root.friendsTab
                pendingFriendsCount: root.pendingFriendsCount
                channelName: root.currentChannelName
                serverId: root.currentServerId
                dmOtherUser: root.dmOtherUser
                pinsOpen: root.pinsOpen
                pinsCount: root.pinsList.length
                memberSidebarVisible: root.memberSidebarVisible

                onFriendsTabSelected: (t) => root.friendsTab = t
                onTogglePinsRequested: {
                    root.searchOpen = false
                    root.pinsOpen = !root.pinsOpen
                    if (root.pinsOpen && root.currentChannelId !== 0)
                        chatClient.requestPins(root.currentChannelId)
                }
                onToggleMembersRequested: root.memberSidebarVisible = !root.memberSidebarVisible
                onSearchChanged: (q) => root.runSearch(q)
                onSearchSubmitted: (q) => root.runSearch(q)
                onSearchCleared: root.searchOpen = false
                onCopyServerIdRequested: {
                    chatClient.copyToClipboard(String(root.currentServerId))
                    root.showToast(qsTr("Copied Invite Server ID #") + root.currentServerId, false)
                }
                onViewDmProfileRequested: {
                    if (root.dmOtherUser && root.dmOtherUser.user_id) {
                        root.showUserProfile(
                            root.dmOtherUser.user_id,
                            root.dmOtherUser.username || "",
                            root.dmOtherUser.avatar_url || "",
                            root.dmOtherUser.display_name || root.dmOtherUser.username || "",
                            "", ""
                        )
                    }
                }
            }

            // Phần thân bên dưới Header
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // ──── KHUNG FRIENDS HUB (Khi ở DM -> Friends) ────
                FriendsPane {
                    visible: root.dmMode && root.friendsViewActive
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    currentTab: root.friendsTab
                    friends: root.friends

                    onMessageFriendRequested: (uid) => chatClient.openDm(uid)
                    onAcceptFriendRequested: (uid) => chatClient.acceptFriend(uid)
                    onRemoveFriendRequested: (uid) => chatClient.removeFriend(uid)
                    onSendRequestSubmitted: (uname) => chatClient.sendFriendRequest(uname)
                    onViewProfileRequested: (uid, uname, av, dn) => root.showUserProfile(uid, uname, av, dn, "", "")
                }

                // ──── KHUNG CHAT CHÍNH (Danh sách tin nhắn + Composer + Kéo thả file) ────
                Rectangle {
                    id: chatCenterPane
                    visible: !(root.dmMode && root.friendsViewActive)
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Theme.background

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ListView {
                                id: msgListView
                                anchors.fill: parent
                                clip: true
                                spacing: 0
                                topMargin: 12
                                bottomMargin: 12
                                boundsBehavior: Flickable.StopAtBounds
                                model: messageModel

                                property bool pinToBottom: true
                                onContentHeightChanged: if (pinToBottom) Qt.callLater(positionViewAtEnd)
                                onMovementStarted: pinToBottom = false
                                onMovementEnded: pinToBottom = atYEnd
                                onCountChanged: {
                                    if (pinToBottom) Qt.callLater(positionViewAtEnd)
                                }

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    width: 8
                                    contentItem: Rectangle {
                                        implicitWidth: 8
                                        radius: 4
                                        color: "#1a1b1e"
                                        opacity: parent.pressed ? 0.9 : 0.6
                                    }
                                }

                                // ── Banner chào mừng đầu kênh kiểu Discord + Nút tải lịch sử cũ ──
                                header: Column {
                                    width: msgListView.width
                                    padding: 20
                                    spacing: 10
                                    visible: root.currentChannelId !== 0

                                    // Nút Load Older Messages khi còn lịch sử cũ trên DB
                                    Rectangle {
                                        visible: root.channelHasMoreHistory
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        height: 30
                                        width: olderLbl.implicitWidth + 28
                                        radius: 15
                                        color: olderArea.containsMouse ? Theme.hoverBg : Theme.surface
                                        border.color: Theme.divider

                                        Label {
                                            id: olderLbl
                                            anchors.centerIn: parent
                                            text: qsTr("↑ Load older messages")
                                            color: Theme.textPrimary
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                        MouseArea {
                                            id: olderArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var firstId = messageModel.firstMessageId()
                                                if (firstId > 0) {
                                                    msgListView.pinToBottom = false
                                                    chatClient.requestOlderHistory(root.currentChannelId, firstId)
                                                }
                                            }
                                        }
                                    }

                                    // Biểu tượng # lớn hoặc Avatar đối phương ở đầu kênh
                                    Column {
                                        visible: !root.channelHasMoreHistory
                                        width: parent.width - 40
                                        spacing: 8

                                        Rectangle {
                                            visible: !root.dmMode
                                            width: 68; height: 68; radius: 34
                                            color: Theme.inputBg
                                            Label {
                                                anchors.centerIn: parent
                                                text: "#"
                                                color: Theme.textPrimary
                                                font.pixelSize: 40
                                                font.bold: true
                                            }
                                        }

                                        AvatarItem {
                                            visible: root.dmMode
                                            size: 68
                                            avatarUrl: root.dmOtherUser ? (root.dmOtherUser.avatar_url || "") : ""
                                            displayName: root.currentChannelName
                                        }

                                        Label {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: root.dmMode
                                                  ? root.currentChannelName
                                                  : (qsTr("Welcome to #") + root.currentChannelName + "!")
                                            color: Theme.textPrimary
                                            font.pixelSize: 26
                                            font.bold: true
                                        }

                                        Label {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: root.dmMode
                                                  ? (qsTr("This is the beginning of your direct message history with ") + root.currentChannelName + ".")
                                                  : (qsTr("This is the start of the #") + root.currentChannelName + qsTr(" channel."))
                                            color: Theme.textMuted
                                            font.pixelSize: 14
                                        }

                                        Rectangle {
                                            width: parent.width
                                            height: 1
                                            color: Theme.divider
                                        }
                                    }
                                }

                                delegate: MessageDelegate {
                                    width: msgListView.width
                                    rowIndex: index
                                    messageId: model.messageId
                                    authorId: model.authorId
                                    username: model.username
                                    avatarUrl: model.avatarUrl
                                    content: model.content
                                    timestamp: model.timestamp
                                    edited: model.edited
                                    deleted: model.deleted
                                    replyToId: model.replyToId
                                    replyUsername: model.replyUsername
                                    replyExcerpt: model.replyExcerpt
                                    forwardedFrom: model.forwardedFrom
                                    reactions: model.reactions
                                    attachments: model.attachments
                                    mentions: model.mentions

                                    readonly property var prevRow: index > 0 ? messageModel.getRow(index - 1) : ({})
                                    prevAuthorId: prevRow.authorId !== undefined ? prevRow.authorId : -1
                                    prevTimestamp: prevRow.timestamp !== undefined ? prevRow.timestamp : 0

                                    currentUserId: root.userId
                                    currentUsername: root.currentUsername
                                    serverOwnerId: root.currentOwnerId
                                    dmMode: root.dmMode
                                    isPinned: root.pinnedIds[model.messageId] === true
                                    isHighlighted: root.highlightedMsgId === model.messageId
                                    customEmojiMap: root.emojiMap

                                    onAvatarClicked: (aid, uname, av) => root.showUserProfile(aid, uname, av, uname, "", "")
                                    onReplyClicked: (mid, aname) => {
                                        root.editingId = 0
                                        root.replyingToId = mid
                                        root.replyingToName = aname
                                        composer.focusInput()
                                    }
                                    onJumpToMessageRequested: (targetId) => root.scrollToMessage(targetId)
                                    onQuickReactionClicked: (mid, em) => chatClient.toggleReaction(mid, em)
                                    onOpenReactionPickerRequested: (mid, globalY) => {
                                        globalReactPopup.targetMsgId = mid
                                        var localPt = root.mapFromGlobal(0, globalY)
                                        globalReactPopup.x = Math.max(16, root.width - globalReactPopup.width - (root.memberSidebarVisible && !root.dmMode ? 260 : 28))
                                        globalReactPopup.y = Math.max(56, Math.min(localPt.y, root.height - globalReactPopup.height - 16))
                                        globalReactPopup.open()
                                    }
                                    onEditClicked: (mid, curText) => {
                                        root.replyingToId = 0
                                        root.replyingToName = ""
                                        root.editingId = mid
                                        composer.messageText = curText
                                        composer.focusInput()
                                    }
                                    onDeleteClicked: (mid) => chatClient.deleteMessage(mid)
                                    onPinToggleClicked: (mid, pinned) => {
                                        if (pinned) chatClient.unpinMessage(root.currentChannelId, mid)
                                        else chatClient.pinMessage(root.currentChannelId, mid)
                                    }
                                    onForwardClicked: (mid) => {
                                        root.forwardMsgId = mid
                                        root.forwardFilter = ""
                                        chatClient.requestDmList()
                                        forwardDialog.open()
                                    }
                                    onImagePreviewRequested: (url, title) => imageModal.show(url, title)
                                }
                            }

                            // ── Thanh nổi "Jump to Present ↓" kiểu Discord khi đang cuộn lên ──
                            Rectangle {
                                visible: !msgListView.atYEnd && messageModel.count > 5
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 8
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                height: 28
                                radius: 8
                                color: "#232428EE"
                                border.color: Theme.accent

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    Label {
                                        Layout.fillWidth: true
                                        text: qsTr("You're viewing older messages")
                                        color: Theme.textSecondary
                                        font.pixelSize: 12
                                    }
                                    Label {
                                        text: qsTr("Jump to Present ↓")
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        msgListView.pinToBottom = true
                                        msgListView.positionViewAtEnd()
                                    }
                                }
                            }

                            // ── Bảng nổi Kết quả Tìm kiếm bên phải (Kiểu Discord) ──
                            Rectangle {
                                visible: root.searchOpen
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                width: Math.min(380, parent.width - 24)
                                color: Theme.surface
                                border.color: Theme.serverBar
                                z: 25

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Label {
                                            Layout.fillWidth: true
                                            text: root.searchResultList.length + qsTr(" Results for “") + root.searchQueryStr + "”"
                                            color: Theme.textPrimary
                                            font.pixelSize: 13
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Label {
                                            text: "✕"
                                            color: Theme.textMuted
                                            font.pixelSize: 14
                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.margins: -6
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.searchOpen = false
                                            }
                                        }
                                    }

                                    Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

                                    ListView {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: true
                                        spacing: 6
                                        model: root.searchResultList
                                        delegate: Rectangle {
                                            width: ListView.view ? ListView.view.width : 340
                                            implicitHeight: sHitCol.implicitHeight + 16
                                            radius: 8
                                            color: sHitArea.containsMouse ? Theme.hoverBg : Theme.background
                                            border.color: Theme.divider

                                            ColumnLayout {
                                                id: sHitCol
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 4
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Label {
                                                        text: modelData.author_name
                                                        color: Theme.textPrimary
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                    }
                                                    Label {
                                                        text: "# " + modelData.channel_name
                                                        color: Theme.textMuted
                                                        font.pixelSize: 11
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    Label {
                                                        text: qsTr("Jump")
                                                        color: Theme.linkColor
                                                        font.pixelSize: 11
                                                        visible: sHitArea.containsMouse
                                                    }
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    text: modelData.content
                                                    color: Theme.textSecondary
                                                    font.pixelSize: 13
                                                    wrapMode: Text.WordWrap
                                                    maximumLineCount: 3
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: sHitArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.jumpToMessage(modelData.channel_id, modelData.id)
                                            }
                                        }
                                    }
                                }
                            }

                            // ── Popover Tin nhắn Ghim kiểu Discord ──
                            Rectangle {
                                visible: root.pinsOpen
                                anchors.top: parent.top
                                anchors.topMargin: 8
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                width: Math.min(400, parent.width - 24)
                                height: Math.min(420, parent.height - 20)
                                radius: 10
                                color: Theme.floatingBg
                                border.color: Theme.divider
                                z: 26

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 44
                                        color: Theme.surface
                                        radius: 10
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 14
                                            anchors.rightMargin: 14
                                            Label { text: "📌"; font.pixelSize: 15 }
                                            Label {
                                                Layout.fillWidth: true
                                                text: qsTr("Pinned Messages")
                                                color: Theme.textPrimary
                                                font.pixelSize: 15
                                                font.bold: true
                                            }
                                            Label {
                                                text: "✕"
                                                color: Theme.textMuted
                                                MouseArea {
                                                    anchors.fill: parent
                                                    anchors.margins: -6
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: root.pinsOpen = false
                                                }
                                            }
                                        }
                                    }

                                    Label {
                                        visible: root.pinsList.length === 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        text: qsTr("This channel doesn't have any\npinned messages… yet.")
                                        color: Theme.textMuted
                                        font.pixelSize: 13
                                    }

                                    ListView {
                                        visible: root.pinsList.length > 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        anchors.margins: 8
                                        clip: true
                                        spacing: 8
                                        model: root.pinsList
                                        delegate: Rectangle {
                                            width: ListView.view ? ListView.view.width - 16 : 360
                                            x: 8
                                            implicitHeight: pinCol.implicitHeight + 18
                                            radius: 8
                                            color: Theme.background
                                            border.color: pinArea.containsMouse ? Theme.accent : Theme.divider

                                            ColumnLayout {
                                                id: pinCol
                                                anchors.fill: parent
                                                anchors.margins: 10
                                                spacing: 4
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    Label {
                                                        text: modelData.username
                                                        color: Theme.textPrimary
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                    Label {
                                                        text: qsTr("Jump")
                                                        color: Theme.linkColor
                                                        font.pixelSize: 11
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: root.jumpToMessage(modelData.channel_id, modelData.id)
                                                        }
                                                    }
                                                    Label {
                                                        text: "✕"
                                                        color: Theme.textMuted
                                                        font.pixelSize: 12
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            anchors.margins: -4
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: chatClient.unpinMessage(root.currentChannelId, modelData.id)
                                                        }
                                                    }
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    text: modelData.content && modelData.content.length > 0
                                                          ? modelData.content : qsTr("[Media attachment]")
                                                    color: Theme.textSecondary
                                                    font.pixelSize: 13
                                                    wrapMode: Text.WordWrap
                                                    maximumLineCount: 4
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            MouseArea {
                                                id: pinArea
                                                anchors.fill: parent
                                                anchors.topMargin: 28
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.jumpToMessage(modelData.channel_id, modelData.id)
                                            }
                                        }
                                    }
                                }
                            }

                            // ── Overlay Kéo & Thả tệp vào khung Chat (Drag & Drop Upload) ──
                            DropArea {
                                id: fileDropArea
                                anchors.fill: parent
                                enabled: root.currentChannelId !== 0
                                onDropped: (drop) => {
                                    if (drop.hasUrls) {
                                        for (var i = 0; i < drop.urls.length; ++i) {
                                            chatClient.uploadAttachment(String(drop.urls[i]))
                                        }
                                    }
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 16
                                    visible: fileDropArea.containsDrag
                                    radius: 12
                                    color: "#5865f233"
                                    border.color: Theme.accent
                                    border.width: 2

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 8
                                        Label {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: "📤"
                                            font.pixelSize: 44
                                        }
                                        Label {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: qsTr("Upload to ") + (root.dmMode ? "@" : "#") + root.currentChannelName
                                            color: Theme.textPrimary
                                            font.pixelSize: 18
                                            font.bold: true
                                        }
                                    }
                                }
                            }
                        }

                        // Thanh nhập tin nhắn + Typing Indicator
                        ComposerBar {
                            id: composer
                            currentChannelId: root.currentChannelId
                            currentServerId: root.currentServerId
                            dmMode: root.dmMode
                            targetName: root.currentChannelName
                            replyingToId: root.replyingToId
                            replyingToName: root.replyingToName
                            editingId: root.editingId
                            pendingAttachments: root.pendingAttachments
                            serverMembers: root.serverMembers
                            customEmojis: root.customEmojis
                            gifResults: root.gifResults
                            typingUsers: root.activeTypingNames

                            onCancelReplyRequested: {
                                root.replyingToId = 0
                                root.replyingToName = ""
                            }
                            onCancelEditRequested: {
                                root.editingId = 0
                                composer.messageText = ""
                            }
                            onRemovePendingAttachmentRequested: (idx) => {
                                var copy = root.pendingAttachments.slice()
                                copy.splice(idx, 1)
                                root.pendingAttachments = copy
                            }
                            onUploadFileRequested: {
                                var p = chatClient.chooseFile()
                                if (p && p.length > 0) chatClient.uploadAttachment(p)
                            }
                            onSendSubmitted: (txt) => root.handleSendMessage(txt)
                            onSendGifRequested: (gUrl) => {
                                chatClient.sendMessage("", root.replyingToId, [
                                    { url: gUrl, kind: "gif", filename: "giphy.gif", size: 0 }
                                ])
                                root.replyingToId = 0
                                root.replyingToName = ""
                            }
                            onOpenAddCustomEmojiRequested: addEmojiDialog.open()
                            onRenameCustomEmojiRequested: (oldSc) => {
                                renameEmojiDialog.oldShortcode = oldSc
                                renameEmojiField.text = oldSc
                                renameEmojiDialog.open()
                            }
                            onDeleteCustomEmojiRequested: (sc) => {
                                if (root.currentServerId !== 0)
                                    chatClient.deleteCustomEmoji(root.currentServerId, sc)
                            }
                        }
                    }
                }

                // ──── CỘT 4: DANH SÁCH THÀNH VIÊN (Online + Offline) ────
                MemberSidebar {
                    visible: !root.dmMode && root.memberSidebarVisible
                    onlineMembers: root.onlineMembers
                    allMembers: root.serverMembers
                    serverOwnerId: root.currentOwnerId
                    currentUserId: root.userId

                    onMemberClicked: (uid, uname, av, dn, bio, st) => {
                        root.showUserProfile(uid, uname, av, dn, bio, st)
                    }
                }
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    // TOAST THÔNG BÁO NỔI PHÍA TRÊN
    // ═══════════════════════════════════════════════════════════════════════
    Rectangle {
        visible: root.toastText.length > 0
        anchors.top: parent.top
        anchors.topMargin: 58
        anchors.horizontalCenter: parent.horizontalCenter
        height: 36
        width: Math.min(root.width - 80, toastLbl.implicitWidth + 32)
        radius: 18
        color: root.toastIsError ? Theme.danger : Theme.floatingBg
        border.color: root.toastIsError ? Theme.danger : Theme.accent
        z: 100

        Label {
            id: toastLbl
            anchors.centerIn: parent
            text: root.toastText
            color: "#ffffff"
            font.pixelSize: 13
            font.bold: true
            elide: Text.ElideRight
            width: parent.width - 24
            horizontalAlignment: Text.AlignHCenter
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    // POPUPS & MODALS DÙNG CHUNG
    // ═══════════════════════════════════════════════════════════════════════

    // 1. Bảng thả Reaction toàn cục
    Popup {
        id: globalReactPopup
        property int targetMsgId: 0
        width: 320
        height: 290
        modal: false
        padding: 0

        background: Rectangle {
            color: Theme.floatingBg
            radius: 10
            border.color: Theme.divider
            clip: true
        }

        onAboutToShow: {
            if (root.dmMode) reactTab.currentIndex = 0
        }

        contentItem: ColumnLayout {
            spacing: 0
            Rectangle {
                Layout.fillWidth: true
                height: 36
                color: Theme.surface
                RowLayout {
                    id: reactTab
                    property int currentIndex: 0
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6

                    Rectangle {
                        height: 26; width: rStdLbl.implicitWidth + 16; radius: 6
                        color: reactTab.currentIndex === 0 ? Theme.activeBg : "transparent"
                        Label { id: rStdLbl; anchors.centerIn: parent; text: qsTr("Standard"); color: Theme.textPrimary; font.pixelSize: 12; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: reactTab.currentIndex = 0 }
                    }
                    Rectangle {
                        visible: !root.dmMode
                        height: 26; width: rCustLbl.implicitWidth + 16; radius: 6
                        color: reactTab.currentIndex === 1 ? Theme.activeBg : "transparent"
                        Label { id: rCustLbl; anchors.centerIn: parent; text: qsTr("Server Custom"); color: Theme.textPrimary; font.pixelSize: 12; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: reactTab.currentIndex = 1 }
                    }
                    Item { Layout.fillWidth: true }
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: reactTab.currentIndex

                ScrollView {
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Flow {
                        width: globalReactPopup.width
                        padding: 12
                        spacing: 6
                        Repeater {
                            model: root.quickEmojiGrid
                            delegate: Rectangle {
                                width: 34; height: 34; radius: 6
                                color: rqArea.containsMouse ? Theme.hoverBg : "transparent"
                                Label { anchors.centerIn: parent; text: modelData; font.pixelSize: 21 }
                                MouseArea {
                                    id: rqArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        chatClient.toggleReaction(globalReactPopup.targetMsgId, modelData)
                                        globalReactPopup.close()
                                    }
                                }
                            }
                        }
                    }
                }

                ScrollView {
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Flow {
                        width: globalReactPopup.width
                        padding: 12
                        spacing: 8
                        Label {
                            visible: root.customEmojis.length === 0
                            text: qsTr("No custom emojis in this server.")
                            color: Theme.textMuted
                            font.pixelSize: 12
                        }
                        Repeater {
                            model: root.customEmojis
                            delegate: Rectangle {
                                width: 36; height: 36; radius: 6
                                color: rceArea.containsMouse ? Theme.hoverBg : "transparent"
                                Image {
                                    anchors.centerIn: parent
                                    width: 24; height: 24
                                    source: modelData.url
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                }
                                MouseArea {
                                    id: rceArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        chatClient.toggleReaction(globalReactPopup.targetMsgId, ":" + modelData.shortcode + ":")
                                        globalReactPopup.close()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. Thẻ Hồ sơ người dùng khác (Discord Profile Card với nút Message & Add Friend!)
    Popup {
        id: profilePopup
        anchors.centerIn: Overlay.overlay
        width: 310
        padding: 0
        modal: false
        background: Rectangle {
            color: Theme.floatingBg
            radius: 12
            border.color: Theme.divider
            clip: true
        }
        contentItem: ColumnLayout {
            spacing: 0

            // Banner màu trên cùng
            Rectangle {
                Layout.fillWidth: true
                height: 70
                color: Theme.avatarColorForName(root.profileTargetDisplayName || root.profileTargetUsername)
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: profBodyCol.implicitHeight + 48

                Rectangle {
                    x: 16; y: -38
                    width: 76; height: 76; radius: 38
                    color: Theme.floatingBg
                    AvatarItem {
                        anchors.centerIn: parent
                        size: 68
                        avatarUrl: root.profileTargetAvatar
                        displayName: root.profileTargetDisplayName || root.profileTargetUsername
                        status: root.profileTargetStatus
                        ringCutoutColor: Theme.floatingBg
                    }
                }

                ColumnLayout {
                    id: profBodyCol
                    anchors.top: parent.top
                    anchors.topMargin: 44
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 16
                    spacing: 8

                    Label {
                        Layout.fillWidth: true
                        text: root.profileTargetDisplayName || root.profileTargetUsername || qsTr("User")
                        color: Theme.textPrimary
                        font.pixelSize: 18
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Label {
                        text: "@" + root.profileTargetUsername
                        color: Theme.textMuted
                        font.pixelSize: 13
                    }

                    Rectangle {
                        visible: root.profileTargetBio.length > 0
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.divider
                    }
                    Label {
                        visible: root.profileTargetBio.length > 0
                        text: qsTr("ABOUT ME")
                        color: Theme.textMuted
                        font.pixelSize: 10
                        font.bold: true
                    }
                    Label {
                        visible: root.profileTargetBio.length > 0
                        Layout.fillWidth: true
                        text: root.profileTargetBio
                        color: Theme.textSecondary
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }

                    // Nút hành động nhanh: Message & Add Friend
                    RowLayout {
                        visible: root.profileTargetUserId !== 0 && root.profileTargetUserId !== root.userId
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            height: 34
                            radius: 6
                            color: dmPopArea.containsMouse ? Theme.accentHover : Theme.accent
                            Label {
                                anchors.centerIn: parent
                                text: qsTr("💬 Message")
                                color: "#ffffff"
                                font.pixelSize: 13
                                font.bold: true
                            }
                            MouseArea {
                                id: dmPopArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    profilePopup.close()
                                    chatClient.openDm(root.profileTargetUserId)
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 108
                            height: 34
                            radius: 6
                            color: addFrPopArea.containsMouse ? Theme.hoverBg : Theme.surface
                            border.color: Theme.divider
                            Label {
                                anchors.centerIn: parent
                                text: qsTr("+ Add Friend")
                                color: Theme.textPrimary
                                font.pixelSize: 12
                                font.bold: true
                            }
                            MouseArea {
                                id: addFrPopArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.profileTargetUsername.length > 0) {
                                        chatClient.sendFriendRequest(root.profileTargetUsername)
                                        profilePopup.close()
                                        root.showToast(qsTr("Friend request sent to @") + root.profileTargetUsername, false)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 3. Modal Xem ảnh phóng to (Lightbox)
    ImagePreviewModal { id: imageModal }

    // 4. Modal Cài đặt 2 cột kiểu Discord + Preset Avatar Popup
    PresetAvatarPopup {
        id: presetAvatarPopup
        onAvatarConfirmed: function(url) {
            settingsModal.applySelectedAvatar(url)
        }
    }

    SettingsModal {
        id: settingsModal
        username: root.currentUsername
        currentDisplayName: root.currentUserDisplayName
        currentBio: root.currentUserBio
        currentAvatarUrl: root.currentUserAvatar
        userStatus: root.currentUserStatus

        onSaveProfileRequested: (dn, bio, av) => {
            chatClient.updateProfile(dn, bio)
            if (av !== root.currentUserAvatar) {
                chatClient.updateProfileAvatar(av)
                root.currentUserAvatar = av
            }
            root.showToast(qsTr("Profile saved!"), false)
        }
        onUploadAvatarFileRequested: {
            var p = chatClient.chooseImageFile()
            if (p && p.length > 0) {
                root.avatarUploadPending = true
                chatClient.uploadAttachment(p)
            }
        }
        onOpenPresetAvatarRequested: presetAvatarPopup.open()
        onLogoutRequested: chatClient.logout()
    }

    // 5. Dialog Tạo / Tham gia Server kiểu Discord
    Dialog {
        id: addServerDialog
        title: qsTr("Create or Join a Server")
        anchors.centerIn: parent
        modal: true
        width: 400
        standardButtons: Dialog.Close

        function openDialog() {
            newServerName.text = ""
            joinServerId.text = ""
            addServerDialog.open()
        }

        contentItem: ColumnLayout {
            spacing: 12

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: qsTr("Your server is where you and your friends hang out. Create yours or enter a Server ID to join an existing one.")
                color: Theme.textMuted
                font.pixelSize: 12
            }

            Label { text: qsTr("CREATE MY OWN"); color: Theme.textMuted; font.pixelSize: 11; font.bold: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                TextField {
                    id: newServerName
                    Layout.fillWidth: true
                    placeholderText: qsTr("e.g. Gaming Lounge")
                    onAccepted: createSrvBtn.clicked()
                }
                Button {
                    id: createSrvBtn
                    text: qsTr("Create")
                    highlighted: true
                    onClicked: {
                        var n = newServerName.text.trim()
                        if (n.length > 0) {
                            chatClient.createServer(n)
                            addServerDialog.close()
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

            Label { text: qsTr("HAVE AN INVITE ID?"); color: Theme.textMuted; font.pixelSize: 11; font.bold: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                TextField {
                    id: joinServerId
                    Layout.fillWidth: true
                    placeholderText: qsTr("Enter Server ID (e.g. 2)")
                    onAccepted: joinSrvBtn.clicked()
                }
                Button {
                    id: joinSrvBtn
                    text: qsTr("Join Server")
                    onClicked: {
                        var raw = joinServerId.text.trim().replace(/^#/, "")
                        if (/^\d+$/.test(raw)) {
                            var sid = parseInt(raw, 10)
                            if (sid > 0) {
                                chatClient.joinServer(sid)
                                addServerDialog.close()
                            }
                        }
                    }
                }
            }
        }
    }

    // 6. Dialog Tạo Channel
    Dialog {
        id: addChannelDialog
        title: qsTr("Create Text Channel")
        anchors.centerIn: parent
        modal: true
        width: 360
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: {
            var n = newChannelName.text.trim().toLowerCase().replace(/\s+/g, "-")
            if (n.length > 0 && root.currentServerId !== 0) {
                chatClient.createChannel(root.currentServerId, n)
                newChannelName.text = ""
            }
        }
        contentItem: ColumnLayout {
            spacing: 8
            Label {
                text: qsTr("CHANNEL NAME")
                color: Theme.textMuted
                font.pixelSize: 11
                font.bold: true
            }
            TextField {
                id: newChannelName
                Layout.fillWidth: true
                placeholderText: qsTr("# new-channel")
                onAccepted: addChannelDialog.accept()
            }
        }
    }

    // 7. Dialog Đổi tên Server / Channel
    Dialog {
        id: renameDialog
        title: root.renameMode === 0 ? qsTr("Rename Server") : qsTr("Rename Channel")
        anchors.centerIn: parent
        modal: true
        width: 360
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: {
            var n = renameField.text.trim()
            if (n.length === 0) return
            if (root.renameMode === 0)
                chatClient.renameServer(root.renameTargetId, n)
            else
                chatClient.renameChannel(root.renameTargetId, n.toLowerCase().replace(/\s+/g, "-"))
        }
        contentItem: ColumnLayout {
            spacing: 8
            TextField {
                id: renameField
                Layout.fillWidth: true
                placeholderText: qsTr("New name")
                onAccepted: renameDialog.accept()
            }
        }
    }

    // 8. Dialog Upload & Đổi tên Custom Emoji
    Dialog {
        id: addEmojiDialog
        title: qsTr("Upload Custom Emoji")
        anchors.centerIn: parent
        modal: true
        width: 340
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: {
            var sc = emojiShortcodeField.text.trim()
            if (sc.length > 0 && root.emojiUploadPath.length > 0 && root.currentServerId !== 0)
                chatClient.uploadCustomEmoji(root.currentServerId, sc, root.emojiUploadPath)
            emojiShortcodeField.text = ""
            root.emojiUploadPath = ""
        }
        contentItem: ColumnLayout {
            spacing: 10
            Label {
                text: qsTr("Emoji shortcode (letters, digits, underscore):")
                color: Theme.textMuted
                font.pixelSize: 12
            }
            TextField {
                id: emojiShortcodeField
                Layout.fillWidth: true
                placeholderText: qsTr("e.g. party_parrot")
            }
            Button {
                Layout.fillWidth: true
                text: root.emojiUploadPath.length > 0
                      ? qsTr("Image Selected ✓")
                      : qsTr("Choose Image (PNG/JPG/GIF/WEBP ≤ 256 KB)")
                onClicked: {
                    var p = chatClient.chooseImageFile()
                    if (p && p.length > 0) root.emojiUploadPath = p
                }
            }
        }
    }

    Dialog {
        id: renameEmojiDialog
        title: qsTr("Rename Custom Emoji")
        anchors.centerIn: parent
        modal: true
        width: 340
        standardButtons: Dialog.Cancel | Dialog.Ok
        property string oldShortcode: ""
        onAccepted: {
            var sc = renameEmojiField.text.trim()
            if (sc.length > 0 && sc !== renameEmojiDialog.oldShortcode && root.currentServerId !== 0)
                chatClient.renameCustomEmoji(root.currentServerId, renameEmojiDialog.oldShortcode, sc)
            renameEmojiField.text = ""
            renameEmojiDialog.oldShortcode = ""
        }
        contentItem: ColumnLayout {
            spacing: 8
            TextField {
                id: renameEmojiField
                Layout.fillWidth: true
                placeholderText: qsTr("New shortcode")
            }
        }
    }

    // 9. Dialog Chuyển tiếp tin nhắn (có ô lọc nhanh!)
    Dialog {
        id: forwardDialog
        title: qsTr("Forward Message")
        anchors.centerIn: parent
        modal: true
        width: 390
        height: 440
        standardButtons: Dialog.Cancel
        contentItem: ColumnLayout {
            spacing: 8
            TextField {
                Layout.fillWidth: true
                placeholderText: qsTr("Search channels or DMs…")
                text: root.forwardFilter
                onTextChanged: root.forwardFilter = text
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.forwardTargetList
                delegate: Rectangle {
                    width: ListView.view ? ListView.view.width : 350
                    height: 38
                    radius: 6
                    color: fwdItemArea.containsMouse ? Theme.accent : "transparent"

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 10
                        text: modelData.label
                        color: fwdItemArea.containsMouse ? "#ffffff" : Theme.textPrimary
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: fwdItemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.forwardMsgId !== 0) {
                                chatClient.forwardMessage(root.forwardMsgId, modelData.channel_id)
                                root.showToast(qsTr("Message forwarded!"), false)
                            }
                            root.forwardMsgId = 0
                            forwardDialog.close()
                        }
                    }
                }
            }
        }
    }

    // 10. Dialog Xác nhận Xóa / Rời Server hoặc Xóa Channel
    Dialog {
        id: confirmActionDialog
        title: root.confirmMode === 2 ? qsTr("Leave Server") : qsTr("Confirm Delete")
        anchors.centerIn: parent
        modal: true
        width: 380
        standardButtons: Dialog.Cancel | Dialog.Ok
        onAccepted: {
            if (root.confirmMode === 0)
                chatClient.deleteServer(root.confirmTargetId)
            else if (root.confirmMode === 1)
                chatClient.deleteChannel(root.confirmTargetId)
            else if (root.confirmMode === 2)
                chatClient.leaveServer(root.confirmTargetId)
            root.confirmTargetId = 0
            root.confirmTargetName = ""
        }
        contentItem: Label {
            width: 340
            wrapMode: Text.WordWrap
            color: Theme.textPrimary
            font.pixelSize: 13
            text: {
                if (root.confirmMode === 0)
                    return qsTr("Are you sure you want to delete server “") + root.confirmTargetName + qsTr("”? All channels and messages will be permanently deleted.")
                if (root.confirmMode === 1)
                    return qsTr("Are you sure you want to delete channel “#") + root.confirmTargetName + qsTr("”? All messages in it will be permanently removed.")
                return qsTr("Are you sure you want to leave “") + root.confirmTargetName + qsTr("”? You can rejoin anytime using its Server ID.")
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    // KẾT NỐI TÍN HIỆU TỪ C++ CHATCLIENT
    // ═══════════════════════════════════════════════════════════════════════
    Connections {
        target: chatClient

        function onAuthOk(userId, username, displayName, avatarUrl, bio) {
            root.userId = userId
            root.currentUsername = username || ""
            root.currentUserDisplayName = displayName || username || ""
            root.currentUserAvatar = avatarUrl || ""
            root.currentUserBio = bio || ""
            chatClient.requestFriends()
            chatClient.requestDmList()
        }

        function onStatusUpdated(status) {
            if (status && status.length > 0)
                root.currentUserStatus = status
        }

        function onUnreadState(channels) {
            var mm = ({})
            for (var i = 0; i < channels.length; ++i) {
                var c = channels[i]
                if (c.unread > 0 || c.mentions > 0)
                    mm[c.channel_id] = { unread: c.unread, mentions: c.mentions }
            }
            root.unreadMap = mm
        }

        function onChannelActivity(channelId) {
            if (!root.friendsViewActive && channelId === root.currentChannelId) return
            var mm = Object.assign({}, root.unreadMap)
            var e = mm[channelId] || { unread: 0, mentions: 0 }
            mm[channelId] = { unread: e.unread + 1, mentions: e.mentions }
            root.unreadMap = mm
        }

        function onMentionPinged(channelId, serverId, messageId, authorName) {
            var mm = Object.assign({}, root.unreadMap)
            var e = mm[channelId] || { unread: 0, mentions: 0 }
            mm[channelId] = { unread: e.unread, mentions: e.mentions + 1 }
            root.unreadMap = mm
        }

        function onChannelHistory(channelId, messages, hasMore) {
            if (channelId === root.currentChannelId) {
                root.channelHasMoreHistory = hasMore
                msgListView.pinToBottom = true
                if (messages.length > 0)
                    chatClient.markChannelRead(channelId, messages[messages.length - 1].id)
                root.clearUnreadLocal(channelId)
                chatClient.requestPins(channelId)
                if (root.pendingJumpId !== 0) {
                    var jid = root.pendingJumpId
                    root.pendingJumpId = 0
                    Qt.callLater(function() { root.scrollToMessage(jid) })
                }
            }
        }

        function onOlderHistoryReceived(channelId, messages, hasMore) {
            if (channelId === root.currentChannelId) {
                root.channelHasMoreHistory = hasMore
            }
        }

        function onMessageReceived(message) {
            if (message.channel_id === root.currentChannelId && !root.friendsViewActive) {
                chatClient.markChannelRead(root.currentChannelId, message.id)
                // Khi tác giả vừa gửi tin nhắn, ẩn typing indicator của họ ngay
                var aid = message.author_id
                if (root.typingMap[aid] !== undefined) {
                    var nextMap = Object.assign({}, root.typingMap)
                    delete nextMap[aid]
                    root.typingMap = nextMap
                    root.refreshTypingNames()
                }
            }
        }

        function onUserTyping(channelId, uid, uname) {
            if (channelId !== root.currentChannelId || uid === root.userId) return
            var nextMap = Object.assign({}, root.typingMap)
            nextMap[uid] = {
                channelId: channelId,
                name: uname,
                expiresAt: Date.now() + 4000
            }
            root.typingMap = nextMap
            root.refreshTypingNames()
        }

        function onFriendsReceived(friends) { root.friends = friends }
        function onDmListReceived(dms) { root.dms = dms }
        function onDmOpened(channelId, otherUser) {
            root.dmMode = true
            root.friendsViewActive = false
            root.dmOtherUser = otherUser
            root.selectChannel(channelId)
        }

        function onSearchResults(query, results, hasMore) {
            root.searchQueryStr = query
            root.searchResultList = results
        }

        function onPinsReceived(channelId, pins) {
            if (channelId !== root.currentChannelId) return
            root.pinsList = pins
            var ids = ({})
            for (var i = 0; i < pins.length; ++i)
                ids[pins[i].id] = true
            root.pinnedIds = ids
        }

        function onPinsChanged(channelId) {
            if (channelId === root.currentChannelId)
                chatClient.requestPins(channelId)
        }

        function onMembersReceived(serverId, members) {
            if (serverId === root.currentServerId)
                root.serverMembers = members
        }

        function onPresenceReceived(serverId, members) {
            if (serverId === root.currentServerId)
                root.onlineMembers = members
        }

        function onCustomEmojisReceived(emojis) {
            root.customEmojis = emojis
            var m = ({})
            for (var i = 0; i < emojis.length; ++i) {
                m[emojis[i].shortcode] = emojis[i].url
            }
            root.emojiMap = m
        }

        function onGifResults(gifs) {
            root.gifResults = gifs
        }

        function onProfileUpdated(avatarUrl, displayName, bio) {
            root.currentUserAvatar = avatarUrl || ""
            root.currentUserDisplayName = displayName || root.currentUserDisplayName
            root.currentUserBio = bio || ""
        }

        function onUserProfileReceived(uid, uname, dName, avUrl, bio, status) {
            if (root.profileTargetUserId === uid) {
                root.profileTargetUsername = uname || root.profileTargetUsername
                root.profileTargetDisplayName = dName || root.profileTargetDisplayName
                root.profileTargetAvatar = avUrl || root.profileTargetAvatar
                root.profileTargetBio = bio || ""
                root.profileTargetStatus = status || ""
            }
        }

        function onAttachmentUploaded(url, kind, filename, size) {
            if (root.avatarUploadPending) {
                root.avatarUploadPending = false
                settingsModal.applySelectedAvatar(url)
                return
            }
            root.pendingAttachments = root.pendingAttachments.concat([
                { url: url, kind: kind, filename: filename, size: size }
            ])
        }

        function onUploadFailed(reason) {
            root.avatarUploadPending = false
            root.showToast(qsTr("Upload failed: ") + reason, true)
        }

        function onErrorReceived(reason) {
            root.showToast(reason, true)
        }
    }
}
