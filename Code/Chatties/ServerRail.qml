import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Rectangle {
    id: root
    Layout.fillHeight: true
    Layout.preferredWidth: 72
    color: Theme.serverBar

    property var  servers: []
    property int  currentServerIndex: 0
    property bool dmMode: false
    property int  userId: 0
    property var  unreadMap: ({})
    property int  dmNotificationCount: 0

    signal homeClicked()
    signal serverSelected(int index)
    signal addServerRequested()
    signal copyServerIdRequested(int serverId, string serverName)
    signal createChannelRequested(int serverId)
    signal renameServerRequested(int serverId, string currentName)
    signal leaveServerRequested(int serverId, string serverName)
    signal deleteServerRequested(int serverId, string serverName)

    // Tính tổng số mention và trạng thái unread của 1 server
    function serverUnreadState(srv) {
        var mentions = 0
        var unread = false
        if (!srv || !srv.channels) return { unread: false, mentions: 0 }
        for (var i = 0; i < srv.channels.length; ++i) {
            var chId = srv.channels[i].id
            var info = root.unreadMap[chId]
            if (info) {
                if (info.unread > 0) unread = true
                if (info.mentions > 0) mentions += info.mentions
            }
        }
        return { unread: unread, mentions: mentions }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 8

        // ── Nút Home / Direct Messages ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 48

            // Thanh trắng bên trái kiểu Discord
            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: root.dmMode ? 40 : (homeArea.containsMouse ? 20 : (root.dmNotificationCount > 0 ? 8 : 0))
                radius: 2
                color: "#ffffff"
                visible: height > 0
                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                id: homeIconBg
                anchors.centerIn: parent
                width: 48; height: 48
                radius: (root.dmMode || homeArea.containsMouse) ? 16 : 24
                color: (root.dmMode || homeArea.containsMouse) ? Theme.accent : Theme.surface

                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on color  { ColorAnimation  { duration: 150 } }

                Image {
                    anchors.centerIn: parent
                    width: 28; height: 28
                    source: "qrc:/app_icon.png"
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                // Badge đỏ góc dưới phải khi có lời mời kết bạn / tin DM mới
                Rectangle {
                    visible: root.dmNotificationCount > 0
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: -2
                    height: 20
                    width: Math.max(20, dmCountLbl.implicitWidth + 10)
                    radius: 10
                    color: Theme.danger
                    border.color: Theme.serverBar
                    border.width: 3

                    Label {
                        id: dmCountLbl
                        anchors.centerIn: parent
                        text: root.dmNotificationCount > 99 ? "99+" : String(root.dmNotificationCount)
                        color: "#ffffff"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }

            MouseArea {
                id: homeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.homeClicked()

                ToolTip.visible: containsMouse
                ToolTip.delay: 250
                ToolTip.text: qsTr("Direct Messages & Friends")
            }
        }

        // Vạch chia ngang 32px
        Rectangle {
            Layout.preferredWidth: 32
            Layout.preferredHeight: 2
            Layout.alignment: Qt.AlignHCenter
            radius: 1
            color: Theme.divider
        }

        // ── Danh sách Server cuộn được ──
        ListView {
            id: serverList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            model: root.servers

            delegate: Item {
                id: srvItem
                width: serverList.width
                height: 48

                readonly property bool isSelected: !root.dmMode && index === root.currentServerIndex
                readonly property var  uState: root.serverUnreadState(modelData)
                readonly property bool isOwner: modelData.owner_id === root.userId

                // Pill trắng bên trái kiểu Discord
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: srvItem.isSelected ? 40
                            : (srvArea.containsMouse ? 20 : ((srvItem.uState.unread || srvItem.uState.mentions > 0) ? 8 : 0))
                    radius: 2
                    color: "#ffffff"
                    visible: height > 0
                    Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }

                // Icon Server (tròn -> squircle khi chọn/hover)
                Rectangle {
                    anchors.centerIn: parent
                    width: 48; height: 48
                    radius: (srvItem.isSelected || srvArea.containsMouse) ? 16 : 24
                    color: srvItem.isSelected
                           ? Theme.accent
                           : (srvArea.containsMouse ? Theme.accent : Theme.avatarColorForName(modelData.name))

                    Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color  { ColorAnimation  { duration: 150 } }

                    Label {
                        anchors.centerIn: parent
                        text: Theme.avatarInitial(modelData.name)
                        color: "#ffffff"
                        font.bold: true
                        font.pixelSize: 18
                    }

                    // Badge số mention đỏ ở góc dưới phải
                    Rectangle {
                        visible: srvItem.uState.mentions > 0
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: -2
                        height: 20
                        width: Math.max(20, srvMentionLbl.implicitWidth + 10)
                        radius: 10
                        color: Theme.danger
                        border.color: Theme.serverBar
                        border.width: 3

                        Label {
                            id: srvMentionLbl
                            anchors.centerIn: parent
                            text: srvItem.uState.mentions > 99 ? "99+" : String(srvItem.uState.mentions)
                            color: "#ffffff"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                MouseArea {
                    id: srvArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                    ToolTip.visible: containsMouse && !srvCtxMenu.opened
                    ToolTip.delay: 200
                    ToolTip.text: modelData.name + "  (ID: " + modelData.id + ")"

                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            srvCtxMenu.popup()
                        } else {
                            root.serverSelected(index)
                        }
                    }

                    Menu {
                        id: srvCtxMenu
                        MenuItem {
                            text: qsTr("Invite People (Copy ID #") + modelData.id + ")"
                            onTriggered: root.copyServerIdRequested(modelData.id, modelData.name)
                        }
                        MenuItem {
                            text: qsTr("Create Channel")
                            onTriggered: {
                                root.serverSelected(index)
                                root.createChannelRequested(modelData.id)
                            }
                        }
                        MenuSeparator {}
                        MenuItem {
                            text: qsTr("Rename Server")
                            visible: srvItem.isOwner
                            height: visible ? implicitHeight : 0
                            onTriggered: root.renameServerRequested(modelData.id, modelData.name)
                        }
                        MenuItem {
                            text: qsTr("Leave Server")
                            visible: !srvItem.isOwner && index > 0
                            height: visible ? implicitHeight : 0
                            onTriggered: root.leaveServerRequested(modelData.id, modelData.name)
                        }
                        MenuItem {
                            text: qsTr("Delete Server")
                            visible: srvItem.isOwner
                            height: visible ? implicitHeight : 0
                            onTriggered: root.deleteServerRequested(modelData.id, modelData.name)
                        }
                    }
                }
            }
        }

        // ── Nút "+" Tạo / Tham gia Server kiểu Discord (xanh lá khi hover) ──
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 48

            Rectangle {
                anchors.centerIn: parent
                width: 48; height: 48
                radius: addSrvArea.containsMouse ? 16 : 24
                color: addSrvArea.containsMouse ? Theme.success : Theme.surface

                Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Behavior on color  { ColorAnimation  { duration: 150 } }

                Label {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -2
                    text: "+"
                    color: addSrvArea.containsMouse ? "#ffffff" : Theme.success
                    font.pixelSize: 28
                    font.weight: Font.Normal
                }
            }

            MouseArea {
                id: addSrvArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.addServerRequested()

                ToolTip.visible: containsMouse
                ToolTip.delay: 250
                ToolTip.text: qsTr("Add or Join a Server")
            }
        }
    }
}
