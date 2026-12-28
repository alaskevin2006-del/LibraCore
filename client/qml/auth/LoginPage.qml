import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: root
    font.family: "Microsoft YaHei"
    // 记录登录请求和错误提示
    property string requestId: ""
    property string errorMessage: ""
    readonly property bool submitting: requestId !== ""
    // 通知主窗口登录成功
    signal loginSucceeded(var user, int expiresIn)

    background: Rectangle { color: "#f5f8f3" }

    // 校验账号和密码，提交登录请求
    function login() {
        if (submitting) return
        errorMessage = ""
        if (!username.text.trim() || !password.text) {
            errorMessage = "请输入账号和密码"
            return
        }
        // 提交登录请求并保存请求编号
        requestId = ApiClient.request("POST", "/api/v1/auth/login", {},
            { username: username.text.trim(), password: password.text }, false)
    }
    // 接收登录结果，保存令牌并通知主窗口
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
            // 通知主窗口切换页面
            root.loginSucceeded(data.user, data.expires_in)
        }
    }
    // 生成输入框图标
    function icon(paths) {
        return "data:image/svg+xml," + encodeURIComponent(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#315846" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">' + paths + '</svg>')
    }

    // 统一账号和密码输入框的样式
    component LoginField: TextField {
        id: field
        required property string glyph
        Layout.fillWidth: true
        Layout.preferredHeight: 46
        enabled: !root.submitting
        leftPadding: 46
        font.pixelSize: 15
        color: "#23483e"
        placeholderTextColor: "#839188"
        background: Rectangle {
            radius: 8
            color: "#fbfcfa"
            border.color: field.activeFocus ? "#305e4d" : "#a8bdae"
            border.width: field.activeFocus ? 2 : 1
            // 显示登录背景
            Image {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                sourceSize: Qt.size(21, 21)
                source: root.icon(field.glyph)
            }
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(1160, root.width - 80, (root.height - 40) * 1.895)
        height: Math.round(width / 1.895)
        radius: 22
        color: "#fffefa"
        border.color: "#e0e9df"

        Item {
            width: Math.round(card.width * 0.51)
            height: card.height
            clip: true
            Image {
                anchors.fill: parent
                source: "../../resources/shuqi-login.png"
                // 从原设计稿中只取左页插画，保留左侧圆角。
                sourceClipRect: Qt.rect(97, 94, 753, 779)
                fillMode: Image.PreserveAspectCrop
                mipmap: true
            }
        }
        // 排列登录表单
        ColumnLayout {
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: card.width * 0.255
            width: card.width * 0.38
            spacing: card.height < 510 ? 10 : 16
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12
                Image {
                    mipmap: true
                    source: "../../resources/shuqi-login.png"
                    sourceClipRect: Qt.rect(1052, 145, 168, 112)
                    Layout.preferredWidth: 84
                    Layout.preferredHeight: 56
                }
                Label {
                    text: "书栖"
                    color: "#184633"
                    font.family: "SimSun"
                    font.pixelSize: 48
                    font.bold: true
                    font.letterSpacing: 3
                }
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 10
                text: "欢迎登录图书馆管理系统"
                color: "#587763"
                font.pixelSize: 16
                font.letterSpacing: 2
            }
            // 输入账号，回车后切换到密码框
            Label { text: "账号"; color: "#23483e"; font.pixelSize: 16; font.bold: true }
            LoginField {
                id: username
                glyph: '<circle cx="12" cy="7" r="4"/><path d="M4 21v-2q0-6 8-6t8 6v2"/>'
                placeholderText: "请输入账号"
                maximumLength: 64
                selectByMouse: true
                onAccepted: password.forceActiveFocus()
            }
            // 输入密码，回车提交登录
            Label { text: "密码"; color: "#23483e"; font.pixelSize: 16; font.bold: true }
            LoginField {
                id: password
                glyph: '<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3M12 14v3"/>'
                placeholderText: "请输入密码"
                echoMode: reveal.checked ? TextInput.Normal : TextInput.Password
                rightPadding: 44
                onAccepted: root.login()
                // 切换密码可见性
                ToolButton {
                    id: reveal
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 42
                    checkable: true
                    Accessible.name: checked ? "隐藏密码" : "显示密码"
                    background: Item {}
                    icon.source: root.icon('<path d="M2 12Q12 -3 22 12Q12 27 2 12Z"/><circle cx="12" cy="12" r="3"/>' +
                                           (checked ? '<path d="M3 3L21 21"/>' : ''))
                    icon.color: "#698475"
                    icon.width: 20
                    icon.height: 20
                }
            }
            // 显示登录失败原因
            Label {
                Layout.fillWidth: true
                visible: root.errorMessage !== ""
                text: root.errorMessage
                color: "#ac3434"
                wrapMode: Text.Wrap
            }
            // 点击登录并防止重复提交
            Button {
                id: loginButton
                Layout.topMargin: 10
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                text: root.submitting ? "正在登录…" : "登录"
                enabled: !root.submitting
                contentItem: Text {
                    text: loginButton.text
                    color: "#fff9e9"
                    font.pixelSize: 19
                    font.bold: true
                    font.letterSpacing: 3
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 8
                    color: !loginButton.enabled ? "#799588" : loginButton.down ? "#15382b" : loginButton.hovered ? "#30664f" : "#1e4d39"
                }
                onClicked: root.login()
            }
        }
    }
}
