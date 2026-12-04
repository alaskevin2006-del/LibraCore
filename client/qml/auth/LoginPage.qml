import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: root
    property string requestId: ""
    property string errorMessage: ""
    readonly property bool submitting: requestId !== ""
    signal loginSucceeded(var user, int expiresIn)
    signal previewRequested(string role)
    background: Rectangle { color: "#f5f6f8" }

    function login() {
        if (submitting) return
        errorMessage = ""
        if (!username.text.trim() || !password.text) {
            errorMessage = "请输入账号和密码"
            return
        }
        requestId = ApiClient.request("POST", "/api/v1/auth/login", {},
            { username: username.text.trim(), password: password.text }, false)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (id !== root.requestId) return
            root.requestId = ""
            if (!result.ok) {
                if (result.status === 401) root.errorMessage = "账号或密码错误"
                else if (result.status === 404) root.errorMessage = "登录接口暂不可用，请联系管理员"
                else if (result.status === 400 || result.status === 422) root.errorMessage = "账号或密码格式不符合要求"
                else if (result.errorKind === "network") root.errorMessage = "网络连接失败，请检查网络后重试"
                else root.errorMessage = "登录失败，请稍后重试"
                return
            }
            let data = result.body ? result.body.data : null
            if (!data || !data.user || !data.user.id
                || typeof data.user.display_name !== "string"
                || (data.user.role !== "reader" && data.user.role !== "admin")
                || data.token_type !== "Bearer"
                || typeof data.access_token !== "string"
                || !Number.isInteger(data.expires_in) || data.expires_in <= 0
                || data.expires_in > 2147483647) {
                root.errorMessage = "登录响应格式不正确，请联系管理员"
                return
            }
            if (!ApiClient.setAccessToken(data.access_token)) {
                root.errorMessage = "登录凭证无效，请联系管理员"
                return
            }
            password.clear()
            root.loginSucceeded(data.user, data.expires_in)
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: 400
        implicitHeight: form.implicitHeight + 64
        radius: 12
        color: "white"
        ColumnLayout {
            id: form
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 32
            spacing: 18
            Label { Layout.alignment: Qt.AlignHCenter; text: "LibraCore"; font.pixelSize: 26; font.bold: true; color: "#303b4c" }
            Label { Layout.alignment: Qt.AlignHCenter; text: "欢迎登录图书馆管理系统"; color: "#909399"; font.pixelSize: 14 }
            Label { text: "账号"; color: "#606266" }
            TextField {
                id: username
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                placeholderText: "请输入账号"
                maximumLength: 64
                enabled: !root.submitting
                selectByMouse: true
                leftPadding: 12
                background: Rectangle { radius: 8; color: "#f6f8fa"; border.color: username.activeFocus ? "#2999d5" : "#e4e8ef" }
                onAccepted: password.forceActiveFocus()
            }
            Label { text: "密码"; color: "#606266" }
            TextField {
                id: password
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                placeholderText: "请输入密码"
                echoMode: TextInput.Password
                enabled: !root.submitting
                leftPadding: 12
                background: Rectangle { radius: 8; color: "#f6f8fa"; border.color: password.activeFocus ? "#2999d5" : "#e4e8ef" }
                onAccepted: root.login()
            }
            Label {
                Layout.fillWidth: true
                visible: root.errorMessage !== ""
                text: root.errorMessage
                color: "#c45656"
                wrapMode: Text.Wrap
            }
            Button {
                id: loginButton
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                text: root.submitting ? "正在登录…" : "登录"
                enabled: !root.submitting
                contentItem: Text { text: loginButton.text; color: "white"; font.pixelSize: 14; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                background: Rectangle { radius: 8; color: !loginButton.enabled ? "#8dc8e5" : loginButton.down ? "#2186ba" : loginButton.hovered ? "#3aa5de" : "#2999d5" }
                onClicked: root.login()
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: "开发预览（不登录）"
                font.pixelSize: 12
                color: "#909399"
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                enabled: !root.submitting
                Button { text: "预览读者端"; flat: true; onClicked: root.previewRequested("reader") }
                Button { text: "预览管理端"; flat: true; onClicked: root.previewRequested("admin") }
            }
        }
    }
}
