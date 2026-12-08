import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    signal backRequested
    signal passwordChanged
    ApiRequest {
        id: request
        onSucceeded: {
            oldPassword.clear();
            newPassword.clear();
            repeatPassword.clear();
            root.passwordChanged();
        }
    }
    ColumnLayout {
        anchors.centerIn: parent
        width: 400
        Button {
            text: "返回"
            enabled: !request.busy
            onClicked: root.backRequested()
        }
        Label {
            text: "修改密码"
            font.pixelSize: 24
        }
        Label {
            text: "成功后所有设备需重新登录"
        }
        TextField {
            id: oldPassword
            Layout.fillWidth: true
            placeholderText: "当前密码"
            echoMode: TextInput.Password
        }
        TextField {
            id: newPassword
            Layout.fillWidth: true
            placeholderText: "新密码（至少 8 个字符）"
            echoMode: TextInput.Password
        }
        TextField {
            id: repeatPassword
            Layout.fillWidth: true
            placeholderText: "再次输入新密码"
            echoMode: TextInput.Password
        }
        Label {
            text: request.error
            color: "#b42318"
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Button {
            text: request.busy ? "提交中…" : "修改并重新登录"
            enabled: !request.busy && oldPassword.text !== "" && newPassword.text.length >= 8 && newPassword.text === repeatPassword.text
            onClicked: request.send("POST", "/api/v1/me/password", {}, {
                current_password: oldPassword.text,
                new_password: newPassword.text
            })
        }
    }
}
