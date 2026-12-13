import QtQuick
import QtQuick.Controls.Basic

// 管理端通用按钮：普通与主要操作两种样式
Button {
    id: control
    property bool primaryAction: false
    property bool dangerAction: false
    font.pixelSize: 14
    padding: 10
    leftPadding: 16
    rightPadding: 16
    implicitWidth: Math.max(76, contentItem.implicitWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? "#a8abb2" : control.dangerAction ? "#c45656" : control.primaryAction ? "white" : "#303133"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 6
        color: !control.enabled ? "#f5f7fa" : control.dangerAction
               ? (control.down ? "#f8d7d7" : control.hovered ? "#fef0f0" : "white")
               : control.primaryAction
               ? (control.down ? "#187eae" : control.hovered ? "#45abd7" : "#2596ca")
               : (control.down ? "#d9ecff" : control.hovered ? "#ecf5ff" : "white")
        border.color: !control.enabled ? "#ebeef5" : control.dangerAction ? "#e6b8b8" : control.primaryAction || control.activeFocus ? "#2596ca" : "#dcdfe6"
    }
}
