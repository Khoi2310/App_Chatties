import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 0

    property int    currentChannelId: 0
    property int    currentServerId: 0
    property bool   dmMode: false
    property string targetName: ""

    property int    replyingToId: 0
    property string replyingToName: ""
    property int    editingId: 0

    property var    pendingAttachments: []
    property var    serverMembers: []
    property var    customEmojis: []
    property var    gifResults: []
    property var    typingUsers: []     // [string username, ...]

    property alias  messageText: composerInput.text

    signal cancelReplyRequested()
    signal cancelEditRequested()
    signal removePendingAttachmentRequested(int index)
    signal uploadFileRequested()
    signal sendSubmitted(string content)
    signal sendGifRequested(string gifUrl)
    signal openAddCustomEmojiRequested()
    signal renameCustomEmojiRequested(string oldShortcode)
    signal deleteCustomEmojiRequested(string shortcode)

    // Danh sách Emoji phân nhóm chuẩn Discord
    readonly property var emojiCategories: [
        {
            title: qsTr("SMILEYS & PEOPLE"),
            items: ["😀","😁","😂","🤣","😊","😍","🥰","😎","🤩","😉","🙂","😴","🤔","😅","🥳","🤯","😢","😭","😡","😱","🙄","🫡","🤗","🤫"]
        },
        {
            title: qsTr("GESTURES & HEARTS"),
            items: ["👍","👎","👏","🙏","🙌","💪","🤝","✌️","🤞","🫶","👀","❤️","🧡","💛","💚","💙","💜","🖤","💔","💯","🔥","✨","⭐","🎉"]
        },
        {
            title: qsTr("GAMING & OBJECTS"),
            items: ["🎮","🕹️","🎧","🎵","🚀","⚡","💎","🏆","📌","💬","📎","☕","🍕","🍔","🍻","🐱","🐶","🦊","🐼","🌙","☀️","✅","❌","💀"]
        }
    ]

    // Gợi ý @mention
    property var mentionMatches: []
    property int mentionTokenStart: -1
    property int mentionIndex: 0

    function focusInput() {
        composerInput.forceActiveFocus()
    }

    function openEmojiTab(tabIdx) {
        composerEmojiTabs.currentIndex = tabIdx
        emojiPopup.open()
    }

    function updateMentionSuggestions() {
        var pos = composerInput.cursorPosition
        var t = composerInput.text
        var i = pos - 1
        while (i >= 0 && /[A-Za-z0-9_]/.test(t.charAt(i))) i--
        if (i >= 0 && t.charAt(i) === "@" && (i === 0 || /\s/.test(t.charAt(i - 1)))) {
            var q = t.substring(i + 1, pos).toLowerCase()
            var out = []
            if (!root.dmMode) {
                if ("everyone".indexOf(q) === 0)
                    out.push({ username: "everyone", display_name: "@everyone (Notify all members)" })
                for (var k = 0; k < root.serverMembers.length; k++) {
                    var m = root.serverMembers[k]
                    var un = String(m.username || "").toLowerCase()
                    var dn = String(m.display_name || "").toLowerCase()
                    if (un.indexOf(q) === 0 || dn.indexOf(q) === 0) out.push(m)
                    if (out.length >= 8) break
                }
            }
            root.mentionTokenStart = i
            root.mentionMatches = out
            root.mentionIndex = 0
            return
        }
        root.mentionTokenStart = -1
        root.mentionMatches = []
    }

    function applyMention(username) {
        if (root.mentionTokenStart < 0) return
        var pos = composerInput.cursorPosition
        var before = composerInput.text.substring(0, root.mentionTokenStart)
        var after = composerInput.text.substring(pos)
        var ins = "@" + username + " "
        composerInput.text = before + ins + after
        composerInput.cursorPosition = (before + ins).length
        root.mentionTokenStart = -1
        root.mentionMatches = []
    }

    function triggerSend() {
        root.sendSubmitted(composerInput.text)
    }

    // ── 1. Banner Đang Reply / Đang Edit gắn liền phía trên hộp nhập ──
    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        visible: root.replyingToId !== 0 || root.editingId !== 0
        height: 32
        radius: 8
        color: Theme.surface

        // Che góc dưới để nối liền với hộp nhập
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 8
            color: Theme.surface
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 8

            Label {
                text: root.editingId !== 0 ? "✏️" : "↩"
                color: Theme.accent
                font.pixelSize: 13
            }

            Label {
                Layout.fillWidth: true
                text: root.editingId !== 0
                      ? qsTr("Editing message — press Enter to save, Esc to cancel")
                      : (qsTr("Replying to @") + root.replyingToName)
                color: Theme.textSecondary
                font.pixelSize: 12
                font.bold: true
                elide: Text.ElideRight
            }

            Rectangle {
                width: 20; height: 20; radius: 10
                color: cancelBannerArea.containsMouse ? Theme.hoverBg : "transparent"
                Label { anchors.centerIn: parent; text: "✕"; color: Theme.textMuted; font.pixelSize: 11 }
                MouseArea {
                    id: cancelBannerArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.editingId !== 0) root.cancelEditRequested()
                        else root.cancelReplyRequested()
                    }
                }
            }
        }
    }

    // ── 2. Khay đính kèm đang chờ gửi ──
    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        visible: root.pendingAttachments.length > 0
        implicitHeight: attFlow.implicitHeight + 20
        color: Theme.inputBg
        radius: 8

        Flow {
            id: attFlow
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            Repeater {
                model: root.pendingAttachments
                delegate: Rectangle {
                    width: 128; height: 96; radius: 8
                    color: Theme.surface
                    border.color: Theme.divider
                    clip: true

                    AnimatedImage {
                        anchors.fill: parent
                        anchors.margins: 4
                        visible: modelData.kind === "image" || modelData.kind === "gif"
                        source: visible ? modelData.url : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 12
                        spacing: 4
                        visible: modelData.kind !== "image" && modelData.kind !== "gif"
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.kind === "audio" ? "🎵" : "📎"
                            font.pixelSize: 24
                        }
                        Label {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.filename || ""
                            color: Theme.textPrimary
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    // Nút xóa tệp khỏi khay
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 4
                        width: 22; height: 22; radius: 11
                        color: rmAttArea.containsMouse ? Theme.danger : Theme.floatingBg
                        Label { anchors.centerIn: parent; text: "✕"; color: "#ffffff"; font.pixelSize: 11; font.bold: true }
                        MouseArea {
                            id: rmAttArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.removePendingAttachmentRequested(index)
                        }
                    }
                }
            }
        }
    }

    // ── 3. Hộp nhập tin nhắn chuẩn Discord ──
    Rectangle {
        id: pillBox
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        height: 46
        radius: 8
        color: Theme.inputBg

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            // Nút "+" Đính kèm file (tròn nhỏ giống Discord)
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: plusHover.containsMouse ? Theme.textPrimary : Theme.textMuted
                opacity: root.currentChannelId !== 0 ? 1.0 : 0.4

                Label {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: "+"
                    color: Theme.inputBg
                    font.pixelSize: 20
                    font.bold: true
                }

                MouseArea {
                    id: plusHover
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.currentChannelId !== 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.uploadFileRequested()
                    ToolTip.visible: containsMouse
                    ToolTip.delay: 250
                    ToolTip.text: qsTr("Upload a File or Image")
                }
            }

            // Ô nhập văn bản
            TextInput {
                id: composerInput
                Layout.fillWidth: true
                Layout.fillHeight: true
                enabled: root.currentChannelId !== 0
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                font.pixelSize: Theme.chatFontScale
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: "#ffffff"
                clip: true

                onAccepted: root.triggerSend()
                onTextChanged: {
                    root.updateMentionSuggestions()
                    if (text.length > 0 && root.currentChannelId !== 0 && root.editingId === 0) {
                        chatClient.sendTyping(root.currentChannelId)
                    }
                }
                onCursorPositionChanged: root.updateMentionSuggestions()

                Keys.onPressed: (event) => {
                    if (root.mentionTokenStart >= 0 && root.mentionMatches.length > 0) {
                        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.applyMention(root.mentionMatches[root.mentionIndex].username)
                            event.accepted = true
                            return
                        } else if (event.key === Qt.Key_Down) {
                            root.mentionIndex = Math.min(root.mentionIndex + 1, root.mentionMatches.length - 1)
                            event.accepted = true
                            return
                        } else if (event.key === Qt.Key_Up) {
                            root.mentionIndex = Math.max(root.mentionIndex - 1, 0)
                            event.accepted = true
                            return
                        } else if (event.key === Qt.Key_Escape) {
                            root.mentionTokenStart = -1
                            root.mentionMatches = []
                            event.accepted = true
                            return
                        }
                    }
                    if (event.key === Qt.Key_Escape) {
                        if (root.editingId !== 0) {
                            root.cancelEditRequested()
                            event.accepted = true
                        } else if (root.replyingToId !== 0) {
                            root.cancelReplyRequested()
                            event.accepted = true
                        }
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: composerInput.text.length === 0 && !composerInput.preeditText
                    text: root.currentChannelId === 0
                          ? qsTr("Select a channel to start chatting")
                          : (qsTr("Message ") + (root.dmMode ? "@" : "#") + root.targetName)
                    color: "#6d6f78"
                    font.pixelSize: Theme.chatFontScale
                    elide: Text.ElideRight
                    width: composerInput.width
                }

                // Popup gợi ý @mention
                Popup {
                    id: mentionPopup
                    parent: composerInput
                    visible: root.mentionTokenStart >= 0 && root.mentionMatches.length > 0
                    width: 280
                    height: Math.min(root.mentionMatches.length * 38 + 12, 250)
                    x: 0
                    y: -height - 10
                    padding: 6
                    closePolicy: Popup.NoAutoClose
                    background: Rectangle {
                        color: Theme.floatingBg
                        radius: 8
                        border.color: Theme.divider
                    }
                    contentItem: ListView {
                        clip: true
                        model: root.mentionMatches
                        currentIndex: root.mentionIndex
                        delegate: Rectangle {
                            width: ListView.view ? ListView.view.width : 260
                            height: 36
                            radius: 6
                            color: (index === root.mentionIndex || mSugArea.containsMouse)
                                   ? Theme.accent : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                AvatarItem {
                                    visible: modelData.username !== "everyone"
                                    size: 24
                                    avatarUrl: modelData.avatar_url || ""
                                    displayName: modelData.display_name || modelData.username
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: (modelData.display_name && modelData.display_name.length > 0)
                                          ? modelData.display_name : modelData.username
                                    color: "#ffffff"
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Label {
                                    visible: modelData.username !== "everyone"
                                    text: "@" + modelData.username
                                    color: (index === root.mentionIndex || mSugArea.containsMouse)
                                           ? "#e0e3ff" : Theme.textMuted
                                    font.pixelSize: 11
                                }
                            }
                            MouseArea {
                                id: mSugArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.applyMention(modelData.username)
                            }
                        }
                    }
                }
            }

            // Nút GIF kiểu badge vuông giống Discord
            Rectangle {
                id: gifBtn
                Layout.preferredWidth: 34
                Layout.preferredHeight: 24
                radius: 4
                color: gifBtnArea.containsMouse || gifPopup.opened ? Theme.textPrimary : Theme.textMuted
                opacity: root.currentChannelId !== 0 ? 1.0 : 0.4

                Label {
                    anchors.centerIn: parent
                    text: "GIF"
                    color: Theme.inputBg
                    font.pixelSize: 11
                    font.bold: true
                }

                MouseArea {
                    id: gifBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.currentChannelId !== 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: gifPopup.open()
                }

                Popup {
                    id: gifPopup
                    width: 380
                    height: 400
                    x: gifBtn.width - width
                    y: -height - 14
                    padding: 10
                    modal: false
                    onAboutToShow: {
                        gifQueryInput.text = ""
                        chatClient.searchGifs("")
                    }
                    background: Rectangle {
                        color: Theme.floatingBg
                        radius: 10
                        border.color: Theme.divider
                    }
                    contentItem: ColumnLayout {
                        spacing: 8
                        Rectangle {
                            Layout.fillWidth: true
                            height: 34
                            radius: 6
                            color: Theme.surface
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                TextInput {
                                    id: gifQueryInput
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary
                                    font.pixelSize: 13
                                    onTextChanged: gifDebounce.restart()
                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: gifQueryInput.text.length === 0
                                        text: qsTr("Search Giphy…")
                                        color: Theme.textMuted
                                        font.pixelSize: 13
                                    }
                                }
                                Label { text: "🔍"; font.pixelSize: 13; opacity: 0.7 }
                            }
                        }
                        Timer {
                            id: gifDebounce
                            interval: 350
                            onTriggered: chatClient.searchGifs(gifQueryInput.text)
                        }
                        GridView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            cellWidth: 118
                            cellHeight: 92
                            model: root.gifResults
                            delegate: Rectangle {
                                width: 112; height: 86; radius: 6
                                color: Theme.surface
                                clip: true
                                AnimatedImage {
                                    anchors.fill: parent
                                    source: modelData.preview
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.sendGifRequested(modelData.url)
                                        gifPopup.close()
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Nút Emoji Picker
            Rectangle {
                id: emojiBtn
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 6
                color: emBtnArea.containsMouse || emojiPopup.opened ? Theme.hoverBg : "transparent"
                opacity: root.currentChannelId !== 0 ? 1.0 : 0.4

                Label {
                    anchors.centerIn: parent
                    text: "😀"
                    font.pixelSize: 19
                }
                MouseArea {
                    id: emBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.currentChannelId !== 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: emojiPopup.open()
                }

                Popup {
                    id: emojiPopup
                    width: 360
                    height: 360
                    x: emojiBtn.width - width
                    y: -height - 14
                    padding: 0
                    modal: false
                    onAboutToShow: {
                        if (root.dmMode) composerEmojiTabs.currentIndex = 0
                        if (root.currentServerId !== 0)
                            chatClient.fetchCustomEmojis(root.currentServerId)
                    }
                    background: Rectangle {
                        color: Theme.floatingBg
                        radius: 10
                        border.color: Theme.divider
                        clip: true
                    }
                    contentItem: ColumnLayout {
                        spacing: 0

                        // Thanh Tab Mặc định / Server Custom Emoji
                        Rectangle {
                            Layout.fillWidth: true
                            height: 38
                            color: Theme.surface
                            RowLayout {
                                id: composerEmojiTabs
                                property int currentIndex: 0
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Rectangle {
                                    height: 28
                                    width: uLbl.implicitWidth + 18
                                    radius: 6
                                    color: composerEmojiTabs.currentIndex === 0 ? Theme.activeBg : "transparent"
                                    Label {
                                        id: uLbl
                                        anchors.centerIn: parent
                                        text: qsTr("😀 Standard")
                                        color: Theme.textPrimary
                                        font.pixelSize: 12
                                        font.bold: composerEmojiTabs.currentIndex === 0
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: composerEmojiTabs.currentIndex = 0
                                    }
                                }

                                Rectangle {
                                    visible: !root.dmMode
                                    height: 28
                                    width: cLbl.implicitWidth + 18
                                    radius: 6
                                    color: composerEmojiTabs.currentIndex === 1 ? Theme.activeBg : "transparent"
                                    Label {
                                        id: cLbl
                                        anchors.centerIn: parent
                                        text: qsTr("✨ Server Emojis (") + root.customEmojis.length + ")"
                                        color: Theme.textPrimary
                                        font.pixelSize: 12
                                        font.bold: composerEmojiTabs.currentIndex === 1
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: composerEmojiTabs.currentIndex = 1
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }

                        StackLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            currentIndex: composerEmojiTabs.currentIndex

                            // Tab 0: Emoji chuẩn theo danh mục
                            ScrollView {
                                id: stdEmojiScroll
                                clip: true
                                contentWidth: availableWidth
                                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                                Column {
                                    width: stdEmojiScroll.availableWidth
                                    padding: 10
                                    spacing: 10

                                    Repeater {
                                        model: root.emojiCategories
                                        delegate: Column {
                                            width: parent.width - 20
                                            spacing: 6
                                            Label {
                                                text: modelData.title
                                                color: Theme.textMuted
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                            Grid {
                                                columns: 8
                                                spacing: 6
                                                Repeater {
                                                    model: modelData.items
                                                    delegate: Rectangle {
                                                        width: 34; height: 34; radius: 6
                                                        color: eCellArea.containsMouse ? Theme.hoverBg : "transparent"
                                                        Label {
                                                            anchors.centerIn: parent
                                                            text: modelData
                                                            font.pixelSize: 21
                                                        }
                                                        MouseArea {
                                                            id: eCellArea
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                composerInput.insert(composerInput.cursorPosition, modelData)
                                                                composerInput.forceActiveFocus()
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Tab 1: Server Custom Emojis + Quản lý
                            ColumnLayout {
                                spacing: 8
                                ScrollView {
                                    id: custEmojiScroll
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    contentWidth: availableWidth
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                                    Flow {
                                        width: custEmojiScroll.availableWidth
                                        padding: 12
                                        spacing: 8

                                        Label {
                                            visible: root.customEmojis.length === 0
                                            text: qsTr("No custom emojis uploaded for this server yet.")
                                            color: Theme.textMuted
                                            font.pixelSize: 12
                                        }

                                        Repeater {
                                            model: root.customEmojis
                                            delegate: Rectangle {
                                                width: 40; height: 40; radius: 6
                                                color: ceArea.containsMouse ? Theme.hoverBg : "transparent"

                                                Image {
                                                    anchors.centerIn: parent
                                                    width: 28; height: 28
                                                    source: modelData.url
                                                    fillMode: Image.PreserveAspectFit
                                                    asynchronous: true
                                                }

                                                MouseArea {
                                                    id: ceArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                    ToolTip.visible: containsMouse
                                                    ToolTip.delay: 200
                                                    ToolTip.text: ":" + modelData.shortcode + ": (Right-click to manage)"
                                                    onClicked: (mouse) => {
                                                        if (mouse.button === Qt.RightButton) {
                                                            ceCtx.popup()
                                                        } else {
                                                            composerInput.insert(composerInput.cursorPosition, ":" + modelData.shortcode + ":")
                                                            composerInput.forceActiveFocus()
                                                        }
                                                    }

                                                    Menu {
                                                        id: ceCtx
                                                        MenuItem {
                                                            text: qsTr("Rename :") + modelData.shortcode + ":"
                                                            onTriggered: {
                                                                emojiPopup.close()
                                                                root.renameCustomEmojiRequested(modelData.shortcode)
                                                            }
                                                        }
                                                        MenuItem {
                                                            text: qsTr("Delete Emoji")
                                                            onTriggered: root.deleteCustomEmojiRequested(modelData.shortcode)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.margins: 8
                                    height: 32
                                    radius: 6
                                    color: addCeArea.containsMouse ? Theme.accentHover : Theme.accent
                                    Label {
                                        anchors.centerIn: parent
                                        text: qsTr("+ Upload Custom Emoji")
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    MouseArea {
                                        id: addCeArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            emojiPopup.close()
                                            root.openAddCustomEmojiRequested()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Nút Gửi nhanh (hiện rõ khi có nội dung hoặc đính kèm)
            Rectangle {
                readonly property bool readyToSend: composerInput.text.trim().length > 0
                                                    || root.pendingAttachments.length > 0
                visible: readyToSend
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 6
                color: sendIconArea.containsMouse ? Theme.accentHover : Theme.accent

                Label {
                    anchors.centerIn: parent
                    text: "➤"
                    color: "#ffffff"
                    font.pixelSize: 14
                }
                MouseArea {
                    id: sendIconArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.triggerSend()
                }
            }
        }
    }

    // ── 4. Thanh Typing Indicator ("● ● ● Alice is typing…") chuẩn Discord ──
    Item {
        Layout.fillWidth: true
        Layout.leftMargin: 22
        Layout.rightMargin: 22
        height: 22

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            visible: root.typingUsers.length > 0

            // Ba chấm nhấp nháy
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Repeater {
                    model: 3
                    Rectangle {
                        width: 5; height: 5; radius: 2.5
                        color: Theme.textPrimary
                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            PauseAnimation { duration: index * 160 }
                            NumberAnimation { from: 0.25; to: 1.0; duration: 350 }
                            NumberAnimation { from: 1.0; to: 0.25; duration: 350 }
                        }
                    }
                }
            }

            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (root.typingUsers.length === 1)
                        return root.typingUsers[0] + qsTr(" is typing…")
                    if (root.typingUsers.length === 2)
                        return root.typingUsers[0] + qsTr(" and ") + root.typingUsers[1] + qsTr(" are typing…")
                    return qsTr("Several people are typing…")
                }
                color: Theme.textSecondary
                font.pixelSize: 11
                font.bold: true
            }
        }
    }
}
