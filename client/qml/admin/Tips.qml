import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 默认仅成功消息自动消失。
Rectangle {
    id: notice
    property string message: ""
    property bool success: false
    property bool autoDismiss: success
    signal dismissed()
    visible: message !== ""
    implicitHeight: Math.max(noticeText.implicitHeight, closeButton.implicitHeight) + 16
    implicitWidth: 300
    radius: 8
    color: success ? "#e2ede1" : "#f6ead3"
    border.color: success ? "#dce6da" : "#e3c58d"
    RowLayout {
        anchors.fill: parent
        anchors.margins: 8
        Label { id: noticeText; Layout.fillWidth: true; text: notice.message; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: notice.success ? "#305e4d" : "#9a5814" }
        ToolButton { id: closeButton; text: "×"; onClicked: notice.dismissed() }
    }
    Timer { id: timeout; interval: 3000; onTriggered: notice.dismissed() }
    onMessageChanged: { timeout.stop(); if (autoDismiss && message !== "") timeout.restart() }
    onAutoDismissChanged: { timeout.stop(); if (autoDismiss && message !== "") timeout.restart() }
}
