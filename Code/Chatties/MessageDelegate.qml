import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import Chatties

Item {
    id: root

    property int    rowIndex: 0
    property int    messageId: 0
    property int    authorId: 0
    property string username: ""
    property string avatarUrl: ""
    property string content: ""
    property double timestamp: 0
    property bool   edited: false
    property bool   deleted: false
    property int    replyToId: 0
    property string replyUsername: ""
    property string replyExcerpt: ""
    property string forwardedFrom: ""
    property var    reactions: []
    property var    attachments: []
    property var    mentions: []

    property int    prevAuthorId: -1
    property double prevTimestamp: 0

    property int    currentUserId: 0
    property string currentUsername: ""
    property int    serverOwnerId: 0
    property bool   dmMode: false
    property bool   isPinned: false
    property bool   isHighlighted: false
    property var    customEmojiMap: ({})

    signal avatarClicked(int authorId, string username, string avatarUrl)
    signal replyClicked(int msgId, string authorName)
    signal jumpToMessageRequested(int targetMsgId)
    signal quickReactionClicked(int msgId, string emoji)
    signal openReactionPickerRequested(int msgId, real globalY)
    signal editClicked(int msgId, string currentContent)
    signal deleteClicked(int msgId)
    signal pinToggleClicked(int msgId, bool currentlyPinned)
    signal forwardClicked(int msgId)
    signal imagePreviewRequested(string url, string title)

    // Tính ngày mới
    readonly property bool isNewDay: {
        if (root.rowIndex <= 0 || root.prevTimestamp <= 0) return true
        var cur  = new Date(root.timestamp * 1000)
        var prev = new Date(root.prevTimestamp * 1000)
        return cur.getFullYear() !== prev.getFullYear()
            || cur.getMonth()    !== prev.getMonth()
            || cur.getDate()     !== prev.getDate()
    }

    // Nhóm tin nhắn liên tiếp cùng tác giả trong vòng 7 phút (khi không phải reply/forward)
    readonly property bool groupedWithPrevious: {
        if (root.isNewDay || root.rowIndex <= 0) return false
        if (root.replyToId !== 0 || (root.forwardedFrom && root.forwardedFrom.length > 0)) return false
        if (root.prevAuthorId !== root.authorId) return false
        return Math.abs(root.timestamp - root.prevTimestamp) < 420
    }

    // Kiểm tra tin nhắn có @nhắc tới chính mình không
    readonly property bool mentionsMe: {
        if (root.deleted) return false
        if (root.mentions && root.mentions.length > 0) {
            for (var i = 0; i < root.mentions.length; ++i) {
                if (Number(root.mentions[i]) === root.currentUserId) return true
            }
        }
        var raw = String(root.content || "")
        if (/@(everyone|here)\b/i.test(raw)) return true
        if (root.currentUsername.length > 0) {
            var re = new RegExp("@" + root.currentUsername + "\\b", "i")
            if (re.test(raw)) return true
        }
        return false
    }

    readonly property real dividerHeight: isNewDay ? 34 : 0
    readonly property real topGap: groupedWithPrevious ? (Theme.compactMessages ? 1 : 2)
                                                       : (Theme.compactMessages ? 6 : 12)
    height: dividerHeight + topGap + bodyContainer.implicitHeight + (Theme.compactMessages ? 2 : 4)

    function formatDateLabel(tsSec) {
        var d = new Date(tsSec * 1000)
        var now = new Date()
        if (d.getFullYear() === now.getFullYear()
            && d.getMonth() === now.getMonth()
            && d.getDate() === now.getDate()) {
            return qsTr("Today")
        }
        var yest = new Date(now.getTime() - 86400000)
        if (d.getFullYear() === yest.getFullYear()
            && d.getMonth() === yest.getMonth()
            && d.getDate() === yest.getDate()) {
            return qsTr("Yesterday")
        }
        return Qt.formatDate(d, "MMMM d, yyyy")
    }

    function escapeHtml(s) {
        return String(s || "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
    }

    // Render Markdown kiểu Discord + :custom_emoji: + URL + @mention
    function formatRichMessage(raw) {
        var text = root.escapeHtml(raw)

        // Tách inline code `...` để không bị đè bởi bold/italic/emoji
        var codeTokens = []
        text = text.replace(/```([\s\S]+?)```/g, function(_, code) {
            var idx = codeTokens.length
            codeTokens.push("<pre style='background-color:#1e1f22; color:#dbdee1; padding:6px; font-family:Consolas,monospace; font-size:12px;'>" + code.trim() + "</pre>")
            return "\u0000CODE" + idx + "\u0000"
        })
        text = text.replace(/`([^`\n]+)`/g, function(_, code) {
            var idx = codeTokens.length
            codeTokens.push("<span style='background-color:#1e1f22; color:#e8eaed; font-family:Consolas,monospace; font-size:12px;'>&nbsp;" + code + "&nbsp;</span>")
            return "\u0000CODE" + idx + "\u0000"
        })

        // URL clickable (bỏ qua link .gif đơn lẻ vì đã render ảnh bên dưới)
        text = text.replace(/(https?:\/\/[^\s<]+)/gi, function(url) {
            return "<a href='" + url + "' style='color:#00a8fc; text-decoration:underline;'>" + url + "</a>"
        })

        // Markdown cơ bản: **bold**, *italic*, __underline__, ~~strike~~
        text = text.replace(/\*\*([^*\n]+)\*\*/g, "<b>$1</b>")
        text = text.replace(/__([^_\n]+)__/g, "<u>$1</u>")
        text = text.replace(/~~([^~\n]+)~~/g, "<s>$1</s>")
        text = text.replace(/\*([^*\n]+)\*/g, "<i>$1</i>")

        // Custom Emoji :shortcode:
        text = text.replace(/:([A-Za-z0-9_]+):/g, function(match, sc) {
            var url = root.customEmojiMap ? root.customEmojiMap[sc] : ""
            if (url) {
                return "<img src='" + url + "' width='22' height='22' align='middle' />"
            }
            return match
        })

        // @mention pill
        text = text.replace(/@([A-Za-z0-9_]+)/g, function(match, name) {
            var isMe = root.currentUsername.length > 0
                       && name.toLowerCase() === root.currentUsername.toLowerCase()
            var isAll = (name === "everyone" || name === "here")
            var col = (isMe || isAll) ? "#dee0fc" : "#c9cdfb"
            var bg  = (isMe || isAll) ? "#5865f2" : "#3c4270"
            return "<span style='background-color:" + bg + "; color:" + col + "; font-weight:600;'>&nbsp;@" + name + "&nbsp;</span>"
        })

        // Xuống dòng
        text = text.replace(/\n/g, "<br/>")

        // Khôi phục các khối code
        text = text.replace(/\u0000CODE(\d+)\u0000/g, function(_, idx) {
            return codeTokens[Number(idx)] || ""
        })

        return text
    }

    readonly property var inlineGifUrls: {
        if (root.deleted) return []
        var urls = []
        var regex = /(https?:\/\/[^\s]+?\.gif(?:\?[^\s]*)?)/gi
        var m
        var raw = String(root.content || "")
        while ((m = regex.exec(raw)) !== null) {
            urls.push(m[1])
        }
        return urls
    }

    readonly property string cleanedText: {
        var raw = String(root.content || "")
        return raw.replace(/(https?:\/\/[^\s]+?\.gif(?:\?[^\s]*)?)/gi, "").trim()
    }

    HoverHandler { id: rowHover }

    // ════════════ 1. VẠCH PHÂN CHIA NGÀY (Today / Yesterday / Date) ════════════
    Item {
        visible: root.isNewDay
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: root.dividerHeight

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.divider
        }

        Rectangle {
            anchors.centerIn: parent
            width: dateText.implicitWidth + 16
            height: dateText.implicitHeight + 4
            radius: 4
            color: Theme.background

            Label {
                id: dateText
                anchors.centerIn: parent
                text: root.formatDateLabel(root.timestamp)
                color: Theme.textMuted
                font.pixelSize: 11
                font.bold: true
            }
        }
    }

    // ════════════ 2. NỀN DÒNG TIN NHẮN (Hover / Mention / Jump Highlight) ════════════
    Rectangle {
        id: rowBg
        anchors.top: parent.top
        anchors.topMargin: root.dividerHeight + (root.groupedWithPrevious ? 0 : 4)
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        color: root.isHighlighted
               ? Theme.accentSoft
               : (root.mentionsMe
                  ? (rowHover.hovered ? Qt.lighter(Theme.mentionBg, 1.08) : Theme.mentionBg)
                  : (rowHover.hovered || morePopup.opened ? Theme.msgHoverBg : "transparent"))

        // Thanh dọc bên trái cho @mention hoặc tin đang được nhảy tới
        Rectangle {
            visible: root.mentionsMe || root.isHighlighted
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 3
            color: root.isHighlighted ? Theme.accent : Theme.mentionBar
        }
    }

    // ════════════ 3. THÂN TIN NHẮN (Gutter trái 68px + Nội dung phải) ════════════
    Item {
        id: bodyContainer
        anchors.top: parent.top
        anchors.topMargin: root.dividerHeight + root.topGap
        anchors.left: parent.left
        anchors.right: parent.right
        implicitHeight: contentCol.implicitHeight

        // Cột trái (68px): Avatar hoặc giờ hh:mm khi hover tin nhắn gộp
        Item {
            id: leftGutter
            anchors.top: parent.top
            anchors.left: parent.left
            width: 68
            height: 40

            AvatarItem {
                visible: !root.groupedWithPrevious
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: root.replyToId !== 0 ? 18 : 2
                size: 40
                avatarUrl: root.avatarUrl
                displayName: root.username
                clickable: true
                onClicked: root.avatarClicked(root.authorId, root.username, root.avatarUrl)
            }

            // Giờ nhỏ hiện ở lề trái khi hover vào dòng tin gộp (chuẩn Discord)
            Label {
                visible: root.groupedWithPrevious && rowHover.hovered
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -8
                text: Qt.formatTime(new Date(root.timestamp * 1000), "hh:mm")
                color: Theme.textMuted
                font.pixelSize: 10
            }
        }

        // Cột nội dung chính
        Column {
            id: contentCol
            anchors.top: parent.top
            anchors.left: leftGutter.right
            anchors.right: parent.right
            anchors.rightMargin: 20
            spacing: 3

            // ── Thanh trích dẫn Reply (click để cuộn tới tin gốc!) ──
            Item {
                visible: root.replyToId !== 0
                width: parent.width
                height: visible ? 20 : 0

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Label {
                        text: "╭──"
                        color: Theme.textMuted
                        font.pixelSize: 11
                    }
                    Label {
                        text: "@" + (root.replyUsername || "user")
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        font.bold: true
                        font.underline: replyBarArea.containsMouse
                    }
                    Label {
                        text: root.replyExcerpt
                        color: replyBarArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                        font.pixelSize: 12
                        width: Math.min(implicitWidth, contentCol.width - 140)
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: replyBarArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.jumpToMessageRequested(root.replyToId)
                }
            }

            // ── Dòng Tên tác giả + Vương miện + Pin icon + Thời gian ──
            Row {
                visible: !root.groupedWithPrevious
                spacing: 6

                Label {
                    text: root.username.length > 0 ? root.username : "?"
                    color: Theme.avatarColorForName(root.username)
                    font.pixelSize: 14
                    font.bold: true
                    font.underline: authorNameArea.containsMouse

                    MouseArea {
                        id: authorNameArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.avatarClicked(root.authorId, root.username, root.avatarUrl)
                    }
                }

                Label {
                    visible: !root.dmMode && root.serverOwnerId !== 0 && root.authorId === root.serverOwnerId
                    text: "👑"
                    font.pixelSize: 12
                    anchors.verticalCenter: parent.verticalCenter
                }

                Label {
                    text: root.formatDateLabel(root.timestamp) === qsTr("Today")
                          ? (qsTr("Today at ") + Qt.formatTime(new Date(root.timestamp * 1000), "hh:mm AP"))
                          : Qt.formatDateTime(new Date(root.timestamp * 1000), "dd/MM/yyyy hh:mm AP")
                    color: Theme.textMuted
                    font.pixelSize: 11
                    anchors.verticalCenter: parent.verticalCenter
                }

                Label {
                    visible: root.isPinned && !root.deleted
                    text: "📌"
                    font.pixelSize: 11
                    opacity: 0.8
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // ── Nhãn Forwarded ──
            Label {
                visible: !root.deleted && root.forwardedFrom.length > 0
                text: "↪ " + qsTr("Forwarded from ") + root.forwardedFrom
                color: Theme.textMuted
                font.pixelSize: 11
                font.italic: true
            }

            // ── Nội dung văn bản RichText ──
            Label {
                id: msgBodyText
                width: parent.width
                visible: root.deleted || root.cleanedText.length > 0
                textFormat: Text.RichText
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.chatFontScale
                color: Theme.textSecondary
                lineHeight: 1.18
                text: root.deleted
                      ? "<i><span style='color:#80848e;'>" + qsTr("Original message was deleted") + "</span></i>"
                      : root.formatRichMessage(root.cleanedText)
                        + (root.edited
                           ? " <span style='color:#80848e; font-size:10px;'>" + qsTr("(edited)") + "</span>"
                           : "")
                onLinkActivated: (link) => Qt.openUrlExternally(link)
            }

            // ── GIF từ link dán trực tiếp ──
            Column {
                visible: !root.deleted && root.inlineGifUrls.length > 0
                spacing: 6
                Repeater {
                    model: root.inlineGifUrls
                    delegate: Rectangle {
                        radius: 8
                        clip: true
                        color: Theme.cardBg
                        width: inlineGif.width
                        height: inlineGif.height

                        AnimatedImage {
                            id: inlineGif
                            source: modelData
                            asynchronous: true
                            cache: true
                            fillMode: Image.PreserveAspectFit
                            width: implicitWidth > 0 ? Math.min(implicitWidth, 340) : 220
                            height: implicitWidth > 0 ? Math.round(width * implicitHeight / implicitWidth) : 160
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.imagePreviewRequested(modelData, "GIF")
                        }
                    }
                }
            }

            // ── Tệp đính kèm (Ảnh / GIF / Audio / File) ──
            Column {
                visible: !root.deleted && root.attachments && root.attachments.length > 0
                spacing: 6

                Repeater {
                    model: root.attachments
                    delegate: Loader {
                        property var att: modelData
                        sourceComponent: {
                            if (modelData.kind === "image" || modelData.kind === "gif") return mediaImageComp
                            if (modelData.kind === "audio") return mediaAudioComp
                            return mediaFileComp
                        }

                        // Ảnh / GIF đính kèm (click mở Lightbox)
                        Component {
                            id: mediaImageComp
                            Rectangle {
                                radius: 8
                                clip: true
                                color: Theme.cardBg
                                border.color: Theme.divider
                                width: attImg.width
                                height: attImg.height

                                AnimatedImage {
                                    id: attImg
                                    source: att.url
                                    asynchronous: true
                                    cache: true
                                    playing: true
                                    fillMode: Image.PreserveAspectFit
                                    readonly property real maxW: 360
                                    readonly property real maxH: 270
                                    readonly property real natW: implicitWidth > 0 ? implicitWidth : 280
                                    readonly property real natH: implicitHeight > 0 ? implicitHeight : 190
                                    readonly property real ratio: Math.min(1.0, Math.min(maxW / natW, maxH / natH))
                                    width: Math.round(natW * ratio)
                                    height: Math.round(natH * ratio)
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.imagePreviewRequested(att.url, att.filename || "")
                                }
                            }
                        }

                        // Trình phát Audio inline
                        Component {
                            id: mediaAudioComp
                            Rectangle {
                                id: audioBox
                                width: 320
                                height: 66
                                radius: 8
                                color: Theme.surface
                                border.color: Theme.divider

                                function fmtMs(ms) {
                                    if (ms <= 0 || isNaN(ms)) return "0:00"
                                    var s = Math.floor(ms / 1000)
                                    return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
                                }

                                MediaPlayer {
                                    id: audioPlayer
                                    source: att.url
                                    audioOutput: AudioOutput {}
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 38
                                        Layout.preferredHeight: 38
                                        radius: 19
                                        color: Theme.accent
                                        Label {
                                            anchors.centerIn: parent
                                            text: audioPlayer.playbackState === MediaPlayer.PlayingState ? "⏸" : "▶"
                                            color: "#ffffff"
                                            font.pixelSize: 15
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: audioPlayer.playbackState === MediaPlayer.PlayingState
                                                       ? audioPlayer.pause() : audioPlayer.play()
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Label {
                                            Layout.fillWidth: true
                                            text: att.filename || qsTr("Audio attachment")
                                            color: Theme.textPrimary
                                            font.pixelSize: 12
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Slider {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 20
                                            from: 0
                                            to: audioPlayer.duration > 0 ? audioPlayer.duration : 1
                                            value: audioPlayer.position
                                            onMoved: audioPlayer.position = value
                                        }
                                        Label {
                                            text: audioBox.fmtMs(audioPlayer.position) + " / " + audioBox.fmtMs(audioPlayer.duration)
                                            color: Theme.textMuted
                                            font.pixelSize: 10
                                        }
                                    }
                                }
                            }
                        }

                        // Thẻ File đính kèm kiểu Discord (có kích thước file + nút tải)
                        Component {
                            id: mediaFileComp
                            Rectangle {
                                width: 310
                                height: 54
                                radius: 8
                                color: Theme.surface
                                border.color: Theme.divider

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 10

                                    Label { text: "📄"; font.pixelSize: 24 }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Label {
                                            Layout.fillWidth: true
                                            text: att.filename || qsTr("Attachment")
                                            color: Theme.linkColor
                                            font.pixelSize: 13
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Label {
                                            text: Theme.formatBytes(att.size)
                                            color: Theme.textMuted
                                            font.pixelSize: 11
                                            visible: text.length > 0
                                        }
                                    }

                                    Label {
                                        text: "⬇"
                                        color: Theme.textMuted
                                        font.pixelSize: 18
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(att.url)
                                }
                            }
                        }
                    }
                }
            }

            // ── Hàng Reaction Chips kiểu Discord ──
            Flow {
                width: parent.width
                spacing: 6
                topPadding: 2
                visible: !root.deleted && root.reactions && root.reactions.length > 0

                Repeater {
                    model: root.reactions
                    delegate: Rectangle {
                        id: rChip
                        height: 26
                        width: rInner.implicitWidth + 16
                        radius: 8
                        color: rChipArea.containsMouse ? Theme.hoverBg : Theme.surface
                        border.color: rChipArea.containsMouse ? Theme.accent : Theme.divider
                        border.width: 1

                        readonly property string rawEmoji: modelData.emoji || ""
                        readonly property bool   isCustom: rawEmoji.startsWith(":") && rawEmoji.endsWith(":")
                        readonly property string scName:   isCustom ? rawEmoji.substring(1, rawEmoji.length - 1) : ""
                        readonly property string scUrl:    isCustom && root.customEmojiMap ? (root.customEmojiMap[scName] || "") : ""

                        Row {
                            id: rInner
                            anchors.centerIn: parent
                            spacing: 5

                            Image {
                                visible: rChip.isCustom && rChip.scUrl.length > 0
                                source: rChip.scUrl
                                width: 16; height: 16
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Label {
                                visible: !rChip.isCustom || rChip.scUrl.length === 0
                                text: rChip.rawEmoji
                                font.pixelSize: 14
                                color: Theme.textPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Label {
                                text: String(modelData.count)
                                color: Theme.textSecondary
                                font.pixelSize: 12
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: rChipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.quickReactionClicked(root.messageId, rChip.rawEmoji)
                        }
                    }
                }
            }
        }
    }

    // ════════════ 4. THANH QUICK-ACTION NỔI KHI HOVER (Chuẩn Discord!) ════════════
    Rectangle {
        id: hoverBar
        visible: (rowHover.hovered || morePopup.opened) && !root.deleted
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.top: rowBg.top
        anchors.topMargin: -14
        height: 32
        width: barRow.implicitWidth + 8
        radius: 6
        color: Theme.surface
        border.color: Theme.divider
        border.width: 1
        z: 20

        component ActionBtn: Rectangle {
            property string iconText: ""
            property string tipText: ""
            signal triggered()

            width: 28; height: 26; radius: 4
            color: actMouse.containsMouse ? Theme.hoverBg : "transparent"

            Label {
                anchors.centerIn: parent
                text: parent.iconText
                font.pixelSize: 14
                color: actMouse.containsMouse ? Theme.textPrimary : Theme.textMuted
            }
            MouseArea {
                id: actMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: parent.triggered()
                ToolTip.visible: containsMouse
                ToolTip.delay: 250
                ToolTip.text: parent.tipText
            }
        }

        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: 2

            ActionBtn {
                iconText: "👍"
                tipText: qsTr("React 👍")
                onTriggered: root.quickReactionClicked(root.messageId, "👍")
            }
            ActionBtn {
                iconText: "❤️"
                tipText: qsTr("React ❤️")
                onTriggered: root.quickReactionClicked(root.messageId, "❤️")
            }
            ActionBtn {
                iconText: "😂"
                tipText: qsTr("React 😂")
                onTriggered: root.quickReactionClicked(root.messageId, "😂")
            }
            ActionBtn {
                iconText: "😀"
                tipText: qsTr("Add Reaction")
                onTriggered: {
                    var gp = hoverBar.mapToGlobal(0, hoverBar.height)
                    root.openReactionPickerRequested(root.messageId, gp.y)
                }
            }
            ActionBtn {
                iconText: "↩"
                tipText: qsTr("Reply")
                onTriggered: root.replyClicked(root.messageId, root.username)
            }
            ActionBtn {
                visible: root.authorId === root.currentUserId
                iconText: "✏️"
                tipText: qsTr("Edit")
                onTriggered: root.editClicked(root.messageId, root.content)
            }
            ActionBtn {
                iconText: "⋯"
                tipText: qsTr("More")
                onTriggered: morePopup.open()
            }
        }

        Popup {
            id: morePopup
            width: 196
            x: hoverBar.width - width
            y: hoverBar.height + 4
            padding: 6
            modal: false
            background: Rectangle {
                color: Theme.floatingBg
                radius: 8
                border.color: Theme.divider
            }
            contentItem: ColumnLayout {
                spacing: 2

                component MenuRow: Rectangle {
                    property string labelText: ""
                    property string rightIcon: ""
                    property bool dangerRow: false
                    signal clicked()

                    Layout.fillWidth: true
                    height: 32
                    radius: 4
                    color: mRowMouse.containsMouse
                           ? (dangerRow ? Theme.danger : Theme.accent)
                           : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        Label {
                            Layout.fillWidth: true
                            text: parent.parent.labelText
                            color: mRowMouse.containsMouse
                                   ? "#ffffff"
                                   : (parent.parent.dangerRow ? Theme.danger : Theme.textSecondary)
                            font.pixelSize: 13
                        }
                        Label {
                            text: parent.parent.rightIcon
                            font.pixelSize: 13
                        }
                    }
                    MouseArea {
                        id: mRowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            morePopup.close()
                            parent.clicked()
                        }
                    }
                }

                MenuRow {
                    labelText: qsTr("Reply")
                    rightIcon: "↩"
                    onClicked: root.replyClicked(root.messageId, root.username)
                }
                MenuRow {
                    labelText: qsTr("Forward Message")
                    rightIcon: "↪"
                    onClicked: root.forwardClicked(root.messageId)
                }
                MenuRow {
                    labelText: root.isPinned ? qsTr("Unpin Message") : qsTr("Pin Message")
                    rightIcon: "📌"
                    onClicked: root.pinToggleClicked(root.messageId, root.isPinned)
                }
                MenuRow {
                    labelText: qsTr("Copy Text")
                    rightIcon: "📋"
                    onClicked: chatClient.copyToClipboard(root.content)
                }
                Rectangle {
                    visible: root.authorId === root.currentUserId
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.divider
                }
                MenuRow {
                    visible: root.authorId === root.currentUserId
                    labelText: qsTr("Edit Message")
                    rightIcon: "✏️"
                    onClicked: root.editClicked(root.messageId, root.content)
                }
                MenuRow {
                    visible: root.authorId === root.currentUserId
                    labelText: qsTr("Delete Message")
                    rightIcon: "🗑️"
                    dangerRow: true
                    onClicked: root.deleteClicked(root.messageId)
                }
            }
        }
    }
}
