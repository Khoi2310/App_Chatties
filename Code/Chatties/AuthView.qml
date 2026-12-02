import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Chatties

Item {
    id: root

    property bool isRegisterMode: false
    property bool submitting: false
    property string errorText: ""
    property bool showLoginPassword: false
    property bool showRegPassword: false
    property bool showServerConfig: false

    // Tính độ mạnh mật khẩu (0..4) cho màn Đăng ký
    function passwordStrength(pw) {
        var s = String(pw || "")
        if (s.length === 0) return 0
        var score = 0
        if (s.length >= 6) score++
        if (s.length >= 10) score++
        if (/[A-Z]/.test(s) && /[a-z]/.test(s)) score++
        if (/\d/.test(s) || /[^A-Za-z0-9]/.test(s)) score++
        return Math.max(1, Math.min(4, score))
    }

    function strengthColor(score) {
        if (score <= 1) return Theme.danger
        if (score === 2) return Theme.warning
        if (score === 3) return "#3ba55d"
        return Theme.success
    }

    function strengthLabel(score) {
        if (score <= 0) return ""
        if (score === 1) return qsTr("Weak")
        if (score === 2) return qsTr("Fair")
        if (score === 3) return qsTr("Good")
        return qsTr("Strong")
    }

    function submitLogin() {
        root.errorText = ""
        var u = loginUsername.text.trim()
        var p = loginPassword.text
        if (u.length === 0 || p.length === 0) {
            root.errorText = qsTr("Please enter both your username and password.")
            return
        }
        if (!chatClient.isConnected) {
            root.errorText = qsTr("Cannot reach server yet — check server address or make sure ServerApp is running.")
            return
        }
        root.submitting = true
        submitTimeout.restart()
        chatClient.login(u, p)
    }

    function submitRegister() {
        root.errorText = ""
        var email = regEmail.text.trim()
        var disp  = regDisplay.text.trim()
        var user  = regUsername.text.trim()
        var pass  = regPassword.text
        var conf  = regConfirm.text

        if (user.length < 3 || user.length > 32 || !/^[A-Za-z0-9_]+$/.test(user)) {
            root.errorText = qsTr("Username must be 3–32 characters (letters, numbers, underscore).")
            return
        }
        if (email.indexOf("@") <= 0 || email.indexOf(".", email.indexOf("@")) < 0) {
            root.errorText = qsTr("Please enter a valid email address.")
            return
        }
        if (pass.length < 6) {
            root.errorText = qsTr("Password must be at least 6 characters long.")
            return
        }
        if (pass !== conf) {
            root.errorText = qsTr("Passwords do not match.")
            return
        }
        if (!chatClient.isConnected) {
            root.errorText = qsTr("Cannot reach server yet — check server address or make sure ServerApp is running.")
            return
        }
        root.submitting = true
        submitTimeout.restart()
        chatClient.registerUser(user, email, pass, disp.length > 0 ? disp : user)
    }

    Timer {
        id: submitTimeout
        interval: 8000
        onTriggered: {
            if (root.submitting) {
                root.submitting = false
                root.errorText = qsTr("Request timed out. Please try again.")
            }
        }
    }

    Connections {
        target: chatClient
        function onAuthError(reason) {
            root.submitting = false
            submitTimeout.stop()
            root.errorText = reason
        }
        function onAuthOk() {
            root.submitting = false
            submitTimeout.stop()
            root.errorText = ""
        }
    }

    // ── Nền Gradient động lấy cảm hứng từ màn đăng nhập Discord ──
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "#1a1c2e" }
            GradientStop { position: 0.5; color: "#232645" }
            GradientStop { position: 1.0; color: "#141522" }
        }
    }

    // Các quầng sáng trang trí chuyển động mượt phía sau
    Rectangle {
        id: orb1
        width: 440; height: 440; radius: 220
        color: Theme.accent
        opacity: 0.14
        x: -90; y: -80
        SequentialAnimation on y {
            loops: Animation.Infinite
            NumberAnimation { from: -80; to: -20; duration: 5200; easing.type: Easing.InOutSine }
            NumberAnimation { from: -20; to: -80; duration: 5200; easing.type: Easing.InOutSine }
        }
    }

    Rectangle {
        id: orb2
        width: 380; height: 380; radius: 190
        color: "#eb459e"
        opacity: 0.10
        x: root.width - 280
        y: root.height - 260
        SequentialAnimation on x {
            loops: Animation.Infinite
            NumberAnimation { from: root.width - 300; to: root.width - 230; duration: 6400; easing.type: Easing.InOutSine }
            NumberAnimation { from: root.width - 230; to: root.width - 300; duration: 6400; easing.type: Easing.InOutSine }
        }
    }

    Rectangle {
        width: 260; height: 260; radius: 130
        color: "#00a8fc"
        opacity: 0.08
        x: root.width * 0.55
        y: 40
    }

    // ── Component nội bộ: Nhãn trường kiểu Discord (IN HOA, ĐẬM) ──
    component FieldLabel: Row {
        property string labelText: ""
        property bool requiredField: true
        spacing: 4
        Label {
            text: parent.labelText
            color: Theme.textMuted
            font.pixelSize: 11
            font.bold: true
            font.letterSpacing: 0.6
        }
        Label {
            visible: parent.requiredField
            text: "*"
            color: Theme.danger
            font.pixelSize: 12
            font.bold: true
        }
    }

    // ── Component nội bộ: Ô nhập kiểu Discord ──
    component DiscordInput: Rectangle {
        id: fieldBox
        property alias text: innerInput.text
        property alias inputItem: innerInput
        property string placeholder: ""
        property bool isPassword: false
        property bool passwordShown: false
        property bool showEyeToggle: false
        signal eyeToggled()
        signal accepted()

        Layout.fillWidth: true
        height: 42
        radius: 6
        color: Theme.fieldBg
        border.width: innerInput.activeFocus ? 1.5 : 1
        border.color: innerInput.activeFocus ? Theme.accent : "#111214"

        Behavior on border.color { ColorAnimation { duration: 140 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 6

            TextInput {
                id: innerInput
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.textPrimary
                font.pixelSize: 14
                selectByMouse: true
                clip: true
                echoMode: (fieldBox.isPassword && !fieldBox.passwordShown)
                          ? TextInput.Password : TextInput.Normal
                selectionColor: Theme.accent
                selectedTextColor: "#ffffff"
                onAccepted: fieldBox.accepted()

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: innerInput.text.length === 0 && !innerInput.preeditText
                    text: fieldBox.placeholder
                    color: "#6d6f78"
                    font.pixelSize: 14
                }
            }

            Rectangle {
                visible: fieldBox.showEyeToggle
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 4
                color: eyeArea.containsMouse ? Theme.hoverBg : "transparent"

                Label {
                    anchors.centerIn: parent
                    text: fieldBox.passwordShown ? "🙈" : "👁"
                    font.pixelSize: 14
                    opacity: eyeArea.containsMouse ? 1.0 : 0.75
                }
                MouseArea {
                    id: eyeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: fieldBox.eyeToggled()
                }
            }
        }
    }

    // ── Thẻ Đăng nhập / Đăng ký trung tâm ──
    ScrollView {
        id: authScroll
        anchors.fill: parent
        contentWidth: availableWidth
        contentHeight: Math.max(availableHeight, cardWrapper.implicitHeight + 48)
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        Item {
            id: cardWrapper
            width: authScroll.availableWidth
            height: Math.max(authScroll.availableHeight, authCard.implicitHeight + 48)
            implicitHeight: authCard.implicitHeight + 48

            // Hiệu ứng bóng đổ nhẹ dưới Card
            Rectangle {
                anchors.centerIn: authCard
                anchors.verticalCenterOffset: 8
                width: authCard.width + 6
                height: authCard.height + 6
                radius: 14
                color: "#000000"
                opacity: 0.42
            }

            Rectangle {
                id: authCard
                anchors.centerIn: parent
                readonly property bool showSidePanel: !root.isRegisterMode && root.width >= 780
                width: showSidePanel ? Math.min(780, root.width - 40)
                                     : Math.min(480, root.width - 32)
                implicitHeight: cardMainRow.implicitHeight + 64
                radius: 12
                color: Theme.background
                border.color: Theme.divider
                border.width: 1

                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                RowLayout {
                    id: cardMainRow
                    anchors.fill: parent
                    anchors.margins: 32
                    spacing: 32

                    // ════════════ CỘT TRÁI: FORM ĐĂNG NHẬP / ĐĂNG KÝ ════════════
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        // Logo nhỏ khi màn hẹp hoặc ở chế độ Đăng ký
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8
                            visible: !authCard.showSidePanel
                            Image {
                                source: "qrc:/app_icon.png"
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }
                            Label {
                                text: "Chatties"
                                color: Theme.textPrimary
                                font.pixelSize: 18
                                font.bold: true
                            }
                        }

                        // Tiêu đề chính
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.isRegisterMode
                                      ? qsTr("Create an account")
                                      : qsTr("Welcome back!")
                                color: Theme.textPrimary
                                font.pixelSize: 24
                                font.bold: true
                            }
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                visible: !root.isRegisterMode
                                text: qsTr("We're so excited to see you again!")
                                color: Theme.textMuted
                                font.pixelSize: 14
                            }
                        }

                        // Hộp thông báo lỗi (nếu có)
                        Rectangle {
                            Layout.fillWidth: true
                            visible: root.errorText.length > 0
                            implicitHeight: errRow.implicitHeight + 16
                            radius: 6
                            color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.14)
                            border.color: Theme.danger
                            border.width: 1

                            RowLayout {
                                id: errRow
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 8
                                Label {
                                    text: "⚠️"
                                    font.pixelSize: 14
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: root.errorText
                                    color: "#ff9b9d"
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }

                        // ── FORM ĐĂNG NHẬP ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: !root.isRegisterMode
                            spacing: 14

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                FieldLabel { labelText: qsTr("USERNAME") }
                                DiscordInput {
                                    id: loginUsername
                                    placeholder: qsTr("Enter your username")
                                    text: chatClient.savedUsername()
                                    onAccepted: loginPassword.inputItem.forceActiveFocus()
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                FieldLabel { labelText: qsTr("PASSWORD") }
                                DiscordInput {
                                    id: loginPassword
                                    placeholder: qsTr("Enter your password")
                                    isPassword: true
                                    passwordShown: root.showLoginPassword
                                    showEyeToggle: true
                                    onEyeToggled: root.showLoginPassword = !root.showLoginPassword
                                    onAccepted: root.submitLogin()
                                }
                            }

                            // Nút Log In kiểu Discord
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                height: 44
                                radius: 6
                                color: !root.submitting
                                       ? (loginBtnArea.containsMouse ? Theme.accentHover : Theme.accent)
                                       : Qt.darker(Theme.accent, 1.3)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    BusyIndicator {
                                        visible: root.submitting
                                        running: root.submitting
                                        width: 20; height: 20
                                    }
                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.submitting ? qsTr("Logging in…") : qsTr("Log In")
                                        color: "#ffffff"
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: loginBtnArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !root.submitting
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.submitLogin()
                                }
                            }

                            // Dòng chuyển sang Đăng ký
                            Row {
                                spacing: 6
                                Label {
                                    text: qsTr("Need an account?")
                                    color: Theme.textMuted
                                    font.pixelSize: 13
                                }
                                Label {
                                    text: qsTr("Register")
                                    color: Theme.linkColor
                                    font.pixelSize: 13
                                    font.bold: true
                                    font.underline: toRegArea.containsMouse
                                    MouseArea {
                                        id: toRegArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.errorText = ""
                                            root.isRegisterMode = true
                                        }
                                    }
                                }
                            }
                        }

                        // ── FORM ĐĂNG KÝ ──
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: root.isRegisterMode
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                FieldLabel { labelText: qsTr("EMAIL") }
                                DiscordInput {
                                    id: regEmail
                                    placeholder: "you@example.com"
                                    onAccepted: regDisplay.inputItem.forceActiveFocus()
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                FieldLabel { labelText: qsTr("DISPLAY NAME"); requiredField: false }
                                DiscordInput {
                                    id: regDisplay
                                    placeholder: qsTr("How others see you in servers & DMs")
                                    onAccepted: regUsername.inputItem.forceActiveFocus()
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                FieldLabel { labelText: qsTr("USERNAME") }
                                DiscordInput {
                                    id: regUsername
                                    placeholder: qsTr("3–32 letters, numbers, or _")
                                    onAccepted: regPassword.inputItem.forceActiveFocus()
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                RowLayout {
                                    Layout.fillWidth: true
                                    FieldLabel { labelText: qsTr("PASSWORD") }
                                    Item { Layout.fillWidth: true }
                                    Label {
                                        readonly property int sc: root.passwordStrength(regPassword.text)
                                        visible: sc > 0
                                        text: root.strengthLabel(sc)
                                        color: root.strengthColor(sc)
                                        font.pixelSize: 11
                                        font.bold: true
                                    }
                                }
                                DiscordInput {
                                    id: regPassword
                                    placeholder: qsTr("At least 6 characters")
                                    isPassword: true
                                    passwordShown: root.showRegPassword
                                    showEyeToggle: true
                                    onEyeToggled: root.showRegPassword = !root.showRegPassword
                                    onAccepted: regConfirm.inputItem.forceActiveFocus()
                                }

                                // Thanh đo độ mạnh mật khẩu 4 nấc
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    visible: regPassword.text.length > 0
                                    readonly property int sc: root.passwordStrength(regPassword.text)
                                    Repeater {
                                        model: 4
                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 4
                                            radius: 2
                                            color: index < parent.sc
                                                   ? root.strengthColor(parent.sc)
                                                   : Theme.fieldBg
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                FieldLabel { labelText: qsTr("CONFIRM PASSWORD") }
                                DiscordInput {
                                    id: regConfirm
                                    placeholder: qsTr("Re-enter your password")
                                    isPassword: true
                                    passwordShown: root.showRegPassword
                                    onAccepted: root.submitRegister()
                                }
                            }

                            // Nút Continue kiểu Discord
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                height: 44
                                radius: 6
                                color: !root.submitting
                                       ? (regBtnArea.containsMouse ? Theme.accentHover : Theme.accent)
                                       : Qt.darker(Theme.accent, 1.3)

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    BusyIndicator {
                                        visible: root.submitting
                                        running: root.submitting
                                        width: 20; height: 20
                                    }
                                    Label {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.submitting ? qsTr("Creating account…") : qsTr("Continue")
                                        color: "#ffffff"
                                        font.pixelSize: 15
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: regBtnArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !root.submitting
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.submitRegister()
                                }
                            }

                            Label {
                                text: qsTr("Already have an account? Log In")
                                color: Theme.linkColor
                                font.pixelSize: 13
                                font.bold: true
                                font.underline: backLoginArea.containsMouse
                                MouseArea {
                                    id: backLoginArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.errorText = ""
                                        root.isRegisterMode = false
                                    }
                                }
                            }
                        }

                        // Thanh trạng thái kết nối Server khi ở chế độ 1 cột
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: !authCard.showSidePanel
                            spacing: 8

                            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.divider }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Rectangle {
                                    width: 9; height: 9; radius: 4.5
                                    color: chatClient.isConnected ? Theme.success : Theme.warning
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: chatClient.isConnected
                                          ? qsTr("Connected to ") + chatClient.serverHost + ":" + chatClient.serverPort
                                          : qsTr("Connecting to ") + chatClient.serverHost + ":" + chatClient.serverPort + "…"
                                    color: Theme.textMuted
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Label {
                                    text: root.showServerConfig ? qsTr("Hide") : qsTr("Server Settings")
                                    color: Theme.linkColor
                                    font.pixelSize: 12
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.showServerConfig = !root.showServerConfig
                                    }
                                }
                            }
                        }

                        // Khung đổi địa chỉ Server (hiện khi bấm Server Settings)
                        Rectangle {
                            Layout.fillWidth: true
                            visible: root.showServerConfig
                            implicitHeight: srvCfgCol.implicitHeight + 20
                            radius: 8
                            color: Theme.surface
                            border.color: Theme.divider

                            ColumnLayout {
                                id: srvCfgCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                Label {
                                    text: qsTr("SERVER ENDPOINT")
                                    color: Theme.textMuted
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    DiscordInput {
                                        id: cfgHost
                                        Layout.fillWidth: true
                                        height: 34
                                        text: chatClient.serverHost
                                        placeholder: "127.0.0.1"
                                    }
                                    DiscordInput {
                                        id: cfgPort
                                        Layout.preferredWidth: 74
                                        Layout.fillWidth: false
                                        height: 34
                                        text: String(chatClient.serverPort)
                                        placeholder: "8080"
                                    }
                                    DiscordInput {
                                        id: cfgMediaPort
                                        Layout.preferredWidth: 74
                                        Layout.fillWidth: false
                                        height: 34
                                        text: String(chatClient.mediaPort)
                                        placeholder: "8081"
                                    }
                                    Rectangle {
                                        Layout.preferredWidth: 68
                                        Layout.preferredHeight: 34
                                        radius: 6
                                        color: saveSrvArea.containsMouse ? Theme.accentHover : Theme.accent
                                        Label {
                                            anchors.centerIn: parent
                                            text: qsTr("Apply")
                                            color: "#ffffff"
                                            font.bold: true
                                            font.pixelSize: 12
                                        }
                                        MouseArea {
                                            id: saveSrvArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                chatClient.setServerEndpoint(
                                                    cfgHost.text,
                                                    parseInt(cfgPort.text, 10) || 8080,
                                                    parseInt(cfgMediaPort.text, 10) || 8081
                                                )
                                                root.showServerConfig = false
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Vạch phân cách dọc giữa 2 cột
                    Rectangle {
                        visible: authCard.showSidePanel
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        color: Theme.divider
                    }

                    // ════════════ CỘT PHẢI: THƯƠNG HIỆU & TRẠNG THÁI SERVER ════════════
                    ColumnLayout {
                        visible: authCard.showSidePanel
                        Layout.preferredWidth: 250
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 14

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 112; height: 112; radius: 28
                            color: Theme.surface
                            border.color: Theme.divider
                            border.width: 1

                            Image {
                                anchors.centerIn: parent
                                width: 76; height: 76
                                source: "qrc:/app_icon.png"
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }
                        }

                        Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("Chatties Desktop")
                            color: Theme.textPrimary
                            font.pixelSize: 18
                            font.bold: true
                        }

                        Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: qsTr("Create servers, hang out in text channels, send GIFs & custom emojis, and message friends in real time.")
                            color: Theme.textMuted
                            font.pixelSize: 12
                            lineHeight: 1.25
                        }

                        // Pill trạng thái kết nối trực tiếp tới Server
                        Rectangle {
                            Layout.fillWidth: true
                            height: 40
                            radius: 8
                            color: Theme.surface
                            border.color: chatClient.isConnected ? "#23a55a55" : "#f0b23255"
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                Rectangle {
                                    width: 10; height: 10; radius: 5
                                    color: chatClient.isConnected ? Theme.success : Theme.warning
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Label {
                                        text: chatClient.isConnected ? qsTr("Server Online") : qsTr("Reconnecting…")
                                        color: Theme.textPrimary
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                    Label {
                                        text: chatClient.serverHost + ":" + chatClient.serverPort
                                        color: Theme.textMuted
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                Label {
                                    text: "⚙️"
                                    font.pixelSize: 14
                                    opacity: srvGearArea.containsMouse ? 1.0 : 0.7
                                    MouseArea {
                                        id: srvGearArea
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.showServerConfig = !root.showServerConfig
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
