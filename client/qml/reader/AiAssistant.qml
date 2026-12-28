pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Item {
    id: root

    readonly property color green: "#245044"
    // 保存聊天消息
    ListModel { id: messages }

    property string requestId: ""
    readonly property bool waiting: requestId !== ""

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (!root.waiting || id !== root.requestId) return
            root.requestId = ""
            const data = result.body && result.body.data
            const reply = data && data.reply
            if (result.ok && typeof reply === "string" && reply.trim()) {
                messages.append({ mine: false, content: reply.trim() })
                return
            }
            const errors = {
                401: "登录已失效，请重新登录。",
                404: "服务器尚未提供 AI 对话接口。",
                429: "提问过于频繁，请稍后再试。",
                504: "小栖回复超时，请重试。"
            }
            if (!input.text) input.text = messages.get(messages.count - 1).content
            messages.append({ mine: false, content: errors[result.status]
                || (result.ok ? "回复格式异常，请重试。" : "小栖暂时无法回复，请稍后再试。") })
        }
    }

    function send() {
        const question = input.text.trim()
        if (!question || waiting) return
        messages.append({ mine: true, content: question })
        input.clear()
        input.forceActiveFocus()
        requestId = ApiClient.request("POST", "/api/v1/ai/chat", {}, { message: question }, true)
    }

    // 展开或收起助手面板
    Button {
        id: launcher
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 18
        width: 58
        height: 58
        text: "🦉"
        font.pixelSize: 30
        Accessible.name: panel.visible ? "收起小栖" : "打开小栖"
        background: Rectangle {
            radius: width / 2
            color: launcher.hovered ? "#39715d" : root.green
        }
        onClicked: panel.visible = !panel.visible
    }

    // 显示助手对话窗口
    Rectangle {
        id: panel
        visible: false
        anchors.right: launcher.right
        anchors.bottom: launcher.top
        anchors.bottomMargin: 10
        width: Math.min(396, root.width - 36)
        height: Math.min(490, root.height - 100)
        radius: 16
        color: "#fffefa"
        border.color: "#b6cdbc"
        onVisibleChanged: if (visible) input.forceActiveFocus()
        MouseArea { anchors.fill: parent; onWheel: wheel => wheel.accepted = true }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10
            // 显示助手标题和窗口操作
            RowLayout {
                Label { text: "🦉"; font.pixelSize: 26 }
                Label {
                    Layout.fillWidth: true
                    text: "书栖 AI 小助手"
                    font.bold: true
                    font.pixelSize: 18
                    color: root.green
                }
                ToolButton {
                    text: "−"
                    Accessible.name: "最小化"
                    onClicked: panel.visible = false
                }
                // 清空会话并停止等待回复
                ToolButton {
                    text: "×"
                    Accessible.name: "关闭并清空对话"
                    ToolTip.visible: hovered
                    ToolTip.text: "关闭并清空对话"
                    onClicked: {
                        root.requestId = ""
                        messages.clear()
                        input.clear()
                        panel.visible = false
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: "#dce6da" }
            Label {
                Layout.fillWidth: true
                color: "#536b60"
                wrapMode: Text.Wrap
                text: "你好，我是小栖！今天想读点什么？"
            }
            // 展示聊天记录
            ListView {
                id: chat
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 10
                model: messages
                // 长消息滚动时列表会重新估算高度，仅在消息新增时定位。
                onCountChanged: Qt.callLater(function() {
                    if (chat.count > 0)
                        chat.positionViewAtIndex(chat.count - 1, ListView.Contain)
                })
                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                }
                delegate: Item {
                    id: row
                    required property bool mine
                    required property string content
                    width: chat.width
                    height: bubble.height
                    Rectangle {
                        id: bubble
                        x: row.mine ? row.width - width : 0
                        width: Math.min(row.width * 0.86, message.implicitWidth + 26)
                        height: message.height + 18
                        radius: 12
                        color: row.mine ? root.green : "#e8f0e5"
                        Label {
                            id: message
                            anchors.centerIn: parent
                            width: parent.width - 26
                            text: row.content
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            font.pixelSize: 15
                            color: row.mine ? "white" : "#203f36"
                        }
                    }
                }
            }
            // 显示等待回复的状态
            RowLayout {
                visible: root.waiting
                BusyIndicator {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    running: visible
                }
                Label { text: "小栖正在思考…"; color: root.green }
            }
            // 输入消息，回车或点击发送
            RowLayout {
                TextField {
                    id: input
                    Layout.fillWidth: true
                    maximumLength: 2000
                    placeholderText: "问问小栖…"
                    onAccepted: root.send()
                    Keys.onEscapePressed: panel.visible = false
                }
                Button {
                    text: "发送"
                    enabled: !root.waiting && input.text.trim().length > 0
                    onClicked: root.send()
                }
            }
        }
    }
}
