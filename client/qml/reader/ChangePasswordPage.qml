import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0
import "../components"

Page {
    id: root
    // 切换昵称和密码两种编辑模式
    property bool nicknameMode: false
    property string initialNickname: ""
    // 通知父页面昵称已保存
    signal nicknameSaved(string name)
    objectName: nicknameMode ? "nicknamePage" : "passwordPage"
    property bool previewMode: false
    property string requestId: ""
    readonly property bool saving: requestId !== ""
    signal backRequested()
    signal passwordChanged()
    background: Rectangle { color: "#f6f8f3" }
    footer: BottomNotice { id: notice }

    // 校验表单并按编辑模式提交
    function submit() {
        if (saving) return
        if (nicknameMode) {
            if (previewMode) return notice.show("预览模式下无法修改昵称")
            const name = nickname.text.trim()
            if (!name || Array.from(name).length > 100)
                return notice.show("昵称需为 1 至 100 个字符")
            notice.show("")
            // 提交新昵称
            requestId = ApiClient.request("PATCH", "/api/v1/me", {}, { display_name: name }, true)
            return
        }
        // 校验原密码、新密码和确认密码
        if (previewMode) return notice.show("预览模式下无法修改密码")
        if (!current.text.trim() || Array.from(current.text).length > 256)
            return notice.show("请输入有效的当前密码")
        const length = Array.from(nextPassword.text).length
        if (!nextPassword.text.trim() || length < 8 || length > 256)
            return notice.show("新密码应为 8 至 256 个字符，不能全为空格")
        if (current.text === nextPassword.text)
            return notice.show("新密码不能与当前密码相同")
        if (confirmation.text !== nextPassword.text)
            return notice.show("两次输入的新密码不一致")
        notice.show("")
        // 提交密码修改请求
        requestId = ApiClient.request("POST", "/api/v1/me/password", {}, {
            current_password: current.text,
            new_password: nextPassword.text
        }, true)
    }

    // 接收保存结果，分别通知昵称更新或密码修改成功
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (!root.saving || id !== root.requestId) return
            root.requestId = ""
            if (root.nicknameMode) {
                const user = result.ok && result.body && result.body.data
                if (user && user.display_name)
                    root.nicknameSaved(user.display_name)
                else
                    notice.show("修改昵称失败，请稍后重试")
                return
            }
            if (result.ok && result.status === 204) {
                root.passwordChanged()
                return
            }
            if (result.code === "PASSWORD_MISMATCH") {
                current.clear()
                current.forceActiveFocus()
                notice.show("当前密码不正确，请重新输入")
            } else if (result.status === 429) {
                notice.show("操作过于频繁，请稍后再试")
            } else {
                notice.show("修改密码失败，请稍后重试")
            }
        }
    }

    // 统一账户输入框样式
    component AccountField: TextField {
        Layout.fillWidth: true
        Layout.preferredHeight: 42
        echoMode: TextInput.Password
        selectByMouse: true
        color: "#203f36"
        leftPadding: 12
        background: Rectangle {
            radius: 6
            color: "#ffffff"
            border.color: parent.activeFocus ? "#305e4d" : "#cedbd1"
        }
    }

    ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        contentHeight: column.implicitHeight + 24
        ColumnLayout {
            id: column
            width: Math.min(560, scroll.availableWidth - 32)
            x: (scroll.availableWidth - width) / 2
            spacing: 12
            enabled: !root.saving
            // 返回上一级页面
            Button { text: "← 返回"; flat: true; onClicked: root.backRequested() }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: form.implicitHeight + 48
                radius: 12
                color: "#fffefa"
                ColumnLayout {
                    id: form
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 16
                    Label { text: root.nicknameMode ? "修改昵称" : "修改密码"; font.pixelSize: 23; font.bold: true; color: "#203f36" }
                    Label { visible: !root.nicknameMode; text: "修改成功后，所有设备都需使用新密码重新登录。"; color: "#50685e" }
                    // 编辑昵称
                    RowLayout {
                        visible: root.nicknameMode
                        Layout.fillWidth: true
                        spacing: 16
                        Label { text: "新昵称"; color: "#203f36" }
                        AccountField {
                            id: nickname
                            echoMode: TextInput.Normal
                            text: root.initialNickname
                            placeholderText: "请输入新昵称"
                            onAccepted: root.submit()
                        }
                    }
                    // 输入原密码并确认新密码
                    GridLayout {
                        visible: !root.nicknameMode
                        Layout.fillWidth: true
                        columns: 2
                        rowSpacing: 14
                        columnSpacing: 16
                        Label { text: "当前密码"; color: "#203f36" }
                        AccountField { id: current; placeholderText: "请输入当前密码"; onAccepted: nextPassword.forceActiveFocus() }
                        Label { text: "新密码"; color: "#203f36" }
                        AccountField { id: nextPassword; placeholderText: "8 至 256 个字符"; onAccepted: confirmation.forceActiveFocus() }
                        Label { text: "确认新密码"; color: "#203f36" }
                        AccountField { id: confirmation; placeholderText: "请再次输入新密码"; onAccepted: root.submit() }
                    }
                    // 保存当前表单
                    Button {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        text: root.saving ? "正在提交…" : (root.nicknameMode ? "保存" : "确认修改")
                        contentItem: Label { text: parent.text; color: "white"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 8; color: parent.down ? "#214637" : "#305e4d" }
                        onClicked: root.submit()
                    }
                }
            }
        }
    }
}
