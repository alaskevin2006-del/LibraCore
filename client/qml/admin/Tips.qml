import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 成功消息自动消失；错误和警告保留，可手动关闭。
Rectangle {
    id: notice
    property string message: ""
    property bool success: false
    signal dismissed()
    visible: message !== ""
    implicitHeight: Math.max(noticeText.implicitHeight, closeButton.implicitHeight) + 16
    implicitWidth: 300
    radius: 6
    color: success ? "#f0f9eb" : "#fff7e6"
    border.color: success ? "#c2e7b0" : "#f3d19e"
    RowLayout {
        anchors.fill: parent
        anchors.margins: 8
        Label { id: noticeText; Layout.fillWidth: true; text: notice.message; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: notice.success ? "#397a29" : "#9a5814" }
        ToolButton { id: closeButton; text: "×"; onClicked: notice.dismissed() }
    }
    Timer { id: timeout; interval: 3000; onTriggered: notice.dismissed() }
    onMessageChanged: { timeout.stop(); if (success && message !== "") timeout.restart() }
    onSuccessChanged: { timeout.stop(); if (success && message !== "") timeout.restart() }
}
