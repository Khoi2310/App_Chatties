import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Popup {
    id: root
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Overlay.overlay.width : 800
    height: Overlay.overlay ? Overlay.overlay.height : 600
    modal: true
    focus: true
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    property string imageUrl: ""
    property string imageTitle: ""

    function show(url, title) {
        root.imageUrl = url || ""
        root.imageTitle = title || ""
        root.open()
    }

    background: Rectangle {
        color: "#000000D8"
    }

    contentItem: Item {
        // Bấm vùng nền tối để đóng
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 12

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: previewImg.width + 8
                height: previewImg.height + 8
                radius: 8
                color: Theme.floatingBg
                border.color: Theme.divider

                AnimatedImage {
                    id: previewImg
                    anchors.centerIn: parent
                    source: root.visible ? root.imageUrl : ""
                    asynchronous: true
                    cache: true
                    playing: true
                    fillMode: Image.PreserveAspectFit
                    readonly property real maxW: Math.max(240, root.width - 120)
                    readonly property real maxH: Math.max(200, root.height - 140)
                    readonly property real natW: implicitWidth > 0 ? implicitWidth : 480
                    readonly property real natH: implicitHeight > 0 ? implicitHeight : 360
                    readonly property real scaleFactor: Math.min(1.5, Math.min(maxW / natW, maxH / natH))
                    width: Math.round(natW * scaleFactor)
                    height: Math.round(natH * scaleFactor)
                }

                MouseArea {
                    anchors.fill: parent
                    // Ngăn sự kiện click xuyên xuống nền tối
                    onClicked: {}
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 16

                Label {
                    visible: root.imageTitle.length > 0
                    text: root.imageTitle
                    color: Theme.textPrimary
                    font.pixelSize: 13
                    font.bold: true
                }

                Label {
                    text: qsTr("Open in Browser ↗")
                    color: Theme.linkColor
                    font.pixelSize: 13
                    font.bold: true
                    font.underline: openOrigArea.containsMouse
                    MouseArea {
                        id: openOrigArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(root.imageUrl)
                    }
                }

                Label {
                    text: qsTr("Copy Link")
                    color: Theme.textMuted
                    font.pixelSize: 13
                    font.underline: copyLinkArea.containsMouse
                    MouseArea {
                        id: copyLinkArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: chatClient.copyToClipboard(root.imageUrl)
                    }
                }
            }
        }

        // Nút đóng góc trên phải
        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 24
            width: 38; height: 38; radius: 19
            color: closeLightArea.containsMouse ? Theme.hoverBg : Theme.floatingBg
            border.color: Theme.divider

            Label {
                anchors.centerIn: parent
                text: "✕"
                color: Theme.textPrimary
                font.pixelSize: 16
                font.bold: true
            }
            MouseArea {
                id: closeLightArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.close()
            }
        }
    }
}
