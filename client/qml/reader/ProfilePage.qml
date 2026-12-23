import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 只展示登录返回的资料，不修改账户信息。
Page {
    id: root
    property var user: ({})
    property bool previewMode: false
    // 请求返回上一页
    signal backRequested()
    background: Rectangle { color: "#f6f8f3" }

    ColumnLayout {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(800, parent.width - 40)
        spacing: 20
        // 返回读者主页面
        Button { text: "← 返回"; flat: true; onClicked: root.backRequested() }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: information.implicitHeight + 48
            radius: 12
            color: "#fffefa"
            ColumnLayout {
                id: information
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 24
                spacing: 20
                Label { text: "个人信息"; font.pixelSize: 23; font.family: "SimSun"; font.bold: true; color: "#203f36" }
                // 逐行显示当前用户的个人资料
                Repeater {
                    model: [
                        { title: "账号", value: root.user.username || "暂无" },
                        { title: "显示姓名", value: root.user.display_name || "暂无" },
                        { title: "角色", value: root.user.role === "reader" ? "读者" : root.user.role === "admin" ? "管理员" : "暂无" },
                        { title: "用户 ID", value: root.user.id || "暂无" }
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 20
                        Label { Layout.preferredWidth: 80; text: modelData.title; font.pixelSize: 14; color: "#62736b" }
                        Label { Layout.fillWidth: true; text: String(modelData.value); textFormat: Text.PlainText; wrapMode: Text.Wrap; font.pixelSize: 14; color: "#203f36" }
                    }
                }
            }
        }
    }
}
