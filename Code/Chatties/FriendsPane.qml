import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Rectangle {
    id: root
    color: Theme.background

    property int currentTab: 0     // 0: Online, 1: All, 2: Pending, 3: Add Friend
    property var friends: []
    property string feedbackMessage: ""
    property bool feedbackError: false

    signal messageFriendRequested(int userId)
    signal acceptFriendRequested(int userId)
    signal removeFriendRequested(int userId)
    signal sendRequestSubmitted(string username)
    signal viewProfileRequested(int userId, string username, string avatarUrl, string displayName)

    readonly property var filteredFriends: {
        var q = filterInput.text.trim().toLowerCase()
        var out = []
        for (var i = 0; i < root.friends.length; ++i) {
            var f = root.friends[i]
            if (root.currentTab === 0 || root.currentTab === 1) {
                if (f.status !== "accepted") continue
            } else if (root.currentTab === 2) {
                if (f.status !== "pending") continue
            } else {
                continue
            }
            if (q.length > 0) {
                var dn = String(f.display_name || "").toLowerCase()
                var un = String(f.username || "").toLowerCase()
                if (dn.indexOf(q) < 0 && un.indexOf(q) < 0) continue
            }
            out.push(f)
        }
        return out
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 16

        // ════════════ TAB 3: ADD FRIEND (Kiểu Discord) ════════════
        ColumnLayout {
            visible: root.currentTab === 3
            Layout.fillWidth: true
            spacing: 12

            Label {
                text: qsTr("ADD FRIEND")
                color: Theme.textPrimary
                font.pixelSize: 15
                font.bold: true
            }
            Label {
                text: qsTr("You can add friends with their Chatties username.")
                color: Theme.textMuted
                font.pixelSize: 13
            }

            Rectangle {
                Layout.fillWidth: true
                height: 52
                radius: 8
                color: Theme.fieldBg
                border.width: addFriendInput.activeFocus ? 1.5 : 1
                border.color: root.feedbackMessage.length > 0
                              ? (root.feedbackError ? Theme.danger : Theme.success)
                              : (addFriendInput.activeFocus ? Theme.accent : Theme.divider)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 10
                    spacing: 10

                    TextInput {
                        id: addFriendInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 15
                        selectByMouse: true
                        clip: true
                        onAccepted: sendBtn.triggerSend()
                        onTextChanged: root.feedbackMessage = ""

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: addFriendInput.text.length === 0 && !addFriendInput.preeditText
                            text: qsTr("You can add friends with their Chatties username")
                            color: Theme.textMuted
                            font.pixelSize: 14
                        }
                    }

                    Rectangle {
                        id: sendBtn
                        readonly property bool canSend: addFriendInput.text.trim().length >= 3
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: sendBtnLbl.implicitWidth + 24
                        radius: 6
                        color: canSend
                               ? (sendBtnArea.containsMouse ? Theme.accentHover : Theme.accent)
                               : Qt.darker(Theme.accent, 1.45)
                        opacity: canSend ? 1.0 : 0.65

                        function triggerSend() {
                            var u = addFriendInput.text.trim()
                            if (u.length < 3) return
                            root.sendRequestSubmitted(u)
                            root.feedbackError = false
                            root.feedbackMessage = qsTr("Friend request sent to @") + u + "!"
                            addFriendInput.text = ""
                        }

                        Label {
                            id: sendBtnLbl
                            anchors.centerIn: parent
                            text: qsTr("Send Friend Request")
                            color: "#ffffff"
                            font.pixelSize: 13
                            font.bold: true
                        }
                        MouseArea {
                            id: sendBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: sendBtn.canSend
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sendBtn.triggerSend()
                        }
                    }
                }
            }

            Label {
                visible: root.feedbackMessage.length > 0
                text: root.feedbackMessage
                color: root.feedbackError ? Theme.danger : Theme.success
                font.pixelSize: 13
            }

            Item { Layout.fillHeight: true }
        }

        // ════════════ TAB 0, 1, 2: DANH SÁCH BẠN BÈ / CHỜ XÁC NHẬN ════════════
        ColumnLayout {
            visible: root.currentTab !== 3
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Ô tìm kiếm trong danh sách bạn bè
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 6
                color: Theme.fieldBg
                border.color: filterInput.activeFocus ? Theme.accent : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8
                    TextInput {
                        id: filterInput
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.textPrimary
                        font.pixelSize: 14
                        clip: true

                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: filterInput.text.length === 0
                            text: qsTr("Search friends")
                            color: Theme.textMuted
                            font.pixelSize: 14
                        }
                    }
                    Label { text: "🔍"; font.pixelSize: 14; opacity: 0.7 }
                }
            }

            Label {
                text: (root.currentTab === 2 ? qsTr("PENDING — ") : qsTr("FRIENDS — "))
                      + root.filteredFriends.length
                color: Theme.textMuted
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 0.5
            }

            // Trạng thái trống đẹp mắt
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.filteredFriends.length === 0
                spacing: 8
                Item { Layout.fillHeight: true }
                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.currentTab === 2 ? "📬" : "👋"
                    font.pixelSize: 42
                }
                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.currentTab === 2
                          ? qsTr("There are no pending friend requests.")
                          : qsTr("No friends here yet — click Add Friend to connect!")
                    color: Theme.textMuted
                    font.pixelSize: 14
                }
                Item { Layout.fillHeight: true }
            }

            ListView {
                id: frListView
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.filteredFriends.length > 0
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.filteredFriends

                delegate: Rectangle {
                    width: frListView.width
                    height: 60
                    radius: 8
                    color: frRowArea.containsMouse ? Theme.hoverBg : "transparent"

                    Rectangle {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        height: 1
                        color: Theme.divider
                        opacity: 0.5
                    }

                    MouseArea {
                        id: frRowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (modelData.status === "accepted") {
                                root.messageFriendRequested(modelData.user_id)
                            } else {
                                root.viewProfileRequested(modelData.user_id, modelData.username,
                                                          modelData.avatar_url || "",
                                                          modelData.display_name || modelData.username)
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        AvatarItem {
                            size: 38
                            avatarUrl: modelData.avatar_url || ""
                            displayName: (modelData.display_name && modelData.display_name.length > 0)
                                         ? modelData.display_name : modelData.username
                            status: modelData.status === "accepted" ? "online" : ""
                            ringCutoutColor: frRowArea.containsMouse ? Theme.hoverBg : Theme.background
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            RowLayout {
                                spacing: 6
                                Label {
                                    text: (modelData.display_name && modelData.display_name.length > 0)
                                          ? modelData.display_name : modelData.username
                                    color: Theme.textPrimary
                                    font.pixelSize: 15
                                    font.bold: true
                                }
                                Label {
                                    visible: frRowArea.containsMouse
                                    text: "@" + modelData.username
                                    color: Theme.textMuted
                                    font.pixelSize: 12
                                }
                            }
                            Label {
                                text: modelData.status === "pending"
                                      ? (modelData.incoming ? qsTr("Incoming Friend Request")
                                                            : qsTr("Outgoing Friend Request"))
                                      : qsTr("Friend")
                                color: Theme.textMuted
                                font.pixelSize: 12
                            }
                        }

                        // Nút Nhắn tin (chỉ cho bạn đã kết bạn)
                        Rectangle {
                            visible: modelData.status === "accepted"
                            width: 36; height: 36; radius: 18
                            color: msgActArea.containsMouse ? Theme.floatingBg : Theme.surface
                            Label { anchors.centerIn: parent; text: "💬"; font.pixelSize: 16 }
                            MouseArea {
                                id: msgActArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.messageFriendRequested(modelData.user_id)
                                ToolTip.visible: containsMouse
                                ToolTip.delay: 200
                                ToolTip.text: qsTr("Message")
                            }
                        }

                        // Nút Chấp nhận lời mời
                        Rectangle {
                            visible: modelData.status === "pending" && modelData.incoming === true
                            width: 36; height: 36; radius: 18
                            color: accArea.containsMouse ? Theme.success : Theme.surface
                            Label {
                                anchors.centerIn: parent
                                text: "✓"
                                color: accArea.containsMouse ? "#ffffff" : Theme.success
                                font.pixelSize: 17
                                font.bold: true
                            }
                            MouseArea {
                                id: accArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.acceptFriendRequested(modelData.user_id)
                                ToolTip.visible: containsMouse
                                ToolTip.delay: 200
                                ToolTip.text: qsTr("Accept")
                            }
                        }

                        // Nút Xóa / Từ chối / Hủy
                        Rectangle {
                            width: 36; height: 36; radius: 18
                            color: remArea.containsMouse ? Theme.danger : Theme.surface
                            Label {
                                anchors.centerIn: parent
                                text: "✕"
                                color: remArea.containsMouse ? "#ffffff" : Theme.textMuted
                                font.pixelSize: 15
                                font.bold: true
                            }
                            MouseArea {
                                id: remArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.removeFriendRequested(modelData.user_id)
                                ToolTip.visible: containsMouse
                                ToolTip.delay: 200
                                ToolTip.text: modelData.status === "pending"
                                              ? qsTr("Ignore / Cancel") : qsTr("Remove Friend")
                            }
                        }
                    }
                }
            }
        }
    }
}
