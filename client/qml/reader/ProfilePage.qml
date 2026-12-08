import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    property var user: ({})
    signal backRequested
    ApiRequest {
        id: read
        onSucceeded: function (data) {
            root.user = data;
            name.text = data.display_name;
            email.text = data.email || "";
        }
    }
    ApiRequest {
        id: write
        onSucceeded: function (data) {
            root.user = data;
            saved.text = "资料已保存";
        }
    }
    Component.onCompleted: read.send("GET", "/api/v1/me")
    ColumnLayout {
        anchors.centerIn: parent
        width: 400
        Button {
            text: "返回"
            onClicked: root.backRequested()
        }
        Label {
            text: "个人信息"
            font.pixelSize: 24
        }
        Label {
            text: "账号：" + (root.user.username || "")
            textFormat: Text.PlainText
        }
        TextField {
            id: name
            objectName: "profileName"
            Layout.fillWidth: true
            placeholderText: "显示姓名"
            maximumLength: 100
        }
        TextField {
            id: email
            Layout.fillWidth: true
            placeholderText: "邮箱（可选）"
            maximumLength: 254
        }
        Label {
            id: saved
            text: read.error || write.error
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Button {
            text: "保存"
            enabled: !read.busy && !write.busy && name.text.trim() !== ""
            onClicked: write.send("PATCH", "/api/v1/me", {}, {
                display_name: name.text.trim(),
                email: email.text.trim() || null
            })
        }
    }
}
