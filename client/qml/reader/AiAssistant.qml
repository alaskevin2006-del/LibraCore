pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    readonly property color green: "#245044"
    ListModel { id: messages }

    // 仅用于预览等待状态和回复气泡。
    Timer {
        id: previewTimer
        interval: 1200
        onTriggered: messages.append({
            mine: false,
            content: "这是示例回复，AI 对话功能尚未接入。"
        })
    }

    function send() {
        const question = input.text.trim()
        if (!question || previewTimer.running) return
        messages.append({ mine: true, content: question })
        input.clear()
        input.forceActiveFocus()
        previewTimer.start()
    }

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
                ToolButton {
                    text: "×"
                    Accessible.name: "关闭并清空对话"
                    ToolTip.visible: hovered
                    ToolTip.text: "关闭并清空对话"
                    onClicked: {
                        previewTimer.stop()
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
            ListView {
                id: chat
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 10
                model: messages
                onContentHeightChanged: Qt.callLater(chat.positionViewAtEnd)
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
            RowLayout {
                visible: previewTimer.running
                BusyIndicator {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    running: visible
                }
                Label { text: "小栖正在思考…"; color: root.green }
            }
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
                    enabled: !previewTimer.running && input.text.trim().length > 0
                    onClicked: root.send()
                }
            }
        }
    }
}
