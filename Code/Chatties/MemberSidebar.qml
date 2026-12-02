import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Rectangle {
    id: root
    Layout.fillHeight: true
    Layout.preferredWidth: 236
    color: Theme.surface

    property var onlineMembers: []
    property var allMembers: []
    property int serverOwnerId: 0
    property int currentUserId: 0

    signal memberClicked(int userId, string username, string avatarUrl, string displayName, string bio, string status)

    readonly property var offlineMembers: {
        var onlineSet = ({})
        for (var i = 0; i < root.onlineMembers.length; ++i) {
            onlineSet[root.onlineMembers[i].user_id] = true
        }
        var out = []
        for (var j = 0; j < root.allMembers.length; ++j) {
            var m = root.allMembers[j]
            if (!onlineSet[m.user_id]) {
                out.push(m)
            }
        }
        return out
    }

    component MemberRow: Rectangle {
        id: mRow
        property var member: ({})
        property bool isOnlineGroup: true

        width: parent ? parent.width : 216
        height: 44
        radius: 6
        color: rowMouse.containsMouse ? Theme.hoverBg : "transparent"
        opacity: isOnlineGroup || rowMouse.containsMouse ? 1.0 : 0.52

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 10

            AvatarItem {
                size: 32
                avatarUrl: mRow.member.avatar_url || ""
                displayName: (mRow.member.display_name && mRow.member.display_name.length > 0)
                             ? mRow.member.display_name : (mRow.member.username || "?")
                status: mRow.isOnlineGroup ? (mRow.member.status || "online") : "offline"
                ringCutoutColor: rowMouse.containsMouse ? Theme.hoverBg : Theme.surface
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Label {
                        Layout.fillWidth: true
                        text: (mRow.member.display_name && mRow.member.display_name.length > 0)
                              ? mRow.member.display_name : (mRow.member.username || "")
                        color: Theme.textPrimary
                        font.pixelSize: 14
                        font.bold: false
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: root.serverOwnerId !== 0 && mRow.member.user_id === root.serverOwnerId
                        text: "👑"
                        font.pixelSize: 12
                    }
                }

                Label {
                    visible: mRow.isOnlineGroup && (mRow.member.bio || "").length > 0
                    Layout.fillWidth: true
                    text: mRow.member.bio || ""
                    color: Theme.textMuted
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.memberClicked(
                mRow.member.user_id,
                mRow.member.username || "",
                mRow.member.avatar_url || "",
                mRow.member.display_name || mRow.member.username || "",
                mRow.member.bio || "",
                mRow.isOnlineGroup ? (mRow.member.status || "online") : "offline"
            )
        }
    }

    ScrollView {
        id: memberScroll
        anchors.fill: parent
        anchors.margins: 10
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        Column {
            width: memberScroll.availableWidth
            spacing: 4

            // Nhóm ONLINE
            Label {
                visible: root.onlineMembers.length > 0
                text: qsTr("ONLINE — ") + root.onlineMembers.length
                color: Theme.textMuted
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 0.5
                leftPadding: 8
                topPadding: 6
                bottomPadding: 4
            }

            Repeater {
                model: root.onlineMembers
                delegate: MemberRow {
                    member: modelData
                    isOnlineGroup: true
                }
            }

            // Nhóm OFFLINE
            Label {
                visible: root.offlineMembers.length > 0
                text: qsTr("OFFLINE — ") + root.offlineMembers.length
                color: Theme.textMuted
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 0.5
                leftPadding: 8
                topPadding: 14
                bottomPadding: 4
            }

            Repeater {
                model: root.offlineMembers
                delegate: MemberRow {
                    member: modelData
                    isOnlineGroup: false
                }
            }

            // Trạng thái trống nếu chưa tải xong
            Label {
                visible: root.onlineMembers.length === 0 && root.offlineMembers.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 40
                text: qsTr("No members found")
                color: Theme.textMuted
                font.pixelSize: 12
            }
        }
    }
}
