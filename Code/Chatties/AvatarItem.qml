import QtQuick
import QtQuick.Controls
import Chatties

Item {
    id: root

    property int    size: 36
    property string avatarUrl: ""
    property string displayName: ""
    property string status: ""          // "" = ẩn chấm trạng thái; "online"|"idle"|"dnd"|"offline"|"invisible"
    property color  ringCutoutColor: Theme.surface
    property bool   clickable: false

    signal clicked()

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    readonly property string resolvedSource: {
        var r = PresetAvatars.resolveAvatarUrl(root.avatarUrl)
        return (r && String(r).trim().length > 0) ? String(r) : ""
    }
    readonly property bool isPreset: PresetAvatars.isPresetUrl(root.avatarUrl)
    readonly property color bgColor: {
        var pc = PresetAvatars.backgroundColorForUrl(root.avatarUrl)
        return pc.length > 0 ? pc : Theme.avatarColorForName(root.displayName || "?")
    }

    Rectangle {
        id: circle
        anchors.fill: parent
        radius: width / 2
        color: root.bgColor
        clip: true

        Label {
            anchors.centerIn: parent
            visible: root.resolvedSource.length === 0 || avatarImg.status !== Image.Ready
            text: Theme.avatarInitial(root.displayName)
            color: "#ffffff"
            font.bold: true
            font.pixelSize: Math.max(11, Math.round(root.size * 0.42))
        }

        Image {
            id: avatarImg
            anchors.fill: parent
            anchors.margins: root.isPreset ? Math.round(root.size * 0.06) : 0
            visible: root.resolvedSource.length > 0
            source: root.resolvedSource
            fillMode: root.isPreset ? Image.PreserveAspectFit : Image.PreserveAspectCrop
            sourceSize: Qt.size(256, 256)
            smooth: true
            mipmap: true
            asynchronous: true
            cache: true
        }
    }

    // Chấm trạng thái kiểu Discord ở góc dưới phải
    Rectangle {
        visible: root.status.length > 0
        width: Math.max(11, Math.round(root.size * 0.34))
        height: width
        radius: width / 2
        color: root.ringCutoutColor
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: -2
        anchors.bottomMargin: -2

        Rectangle {
            id: statusDot
            anchors.centerIn: parent
            width: parent.width - 4
            height: width
            radius: width / 2
            color: Theme.statusColor(root.status)

            // Gạch ngang nhỏ cho DND giống Discord
            Rectangle {
                visible: String(root.status).toLowerCase() === "dnd"
                anchors.centerIn: parent
                width: Math.max(4, parent.width - 4)
                height: 2
                radius: 1
                color: root.ringCutoutColor
            }

            // Chấm rỗng bên trong cho Invisible/Offline giống Discord
            Rectangle {
                visible: String(root.status).toLowerCase() === "invisible"
                         || String(root.status).toLowerCase() === "offline"
                anchors.centerIn: parent
                width: Math.max(3, parent.width - 4)
                height: width
                radius: width / 2
                color: root.ringCutoutColor
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
