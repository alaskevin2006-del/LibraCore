import QtQuick
import QtQuick.Controls.Basic

// 管理端通用按钮：普通与主要操作两种样式
Button {
    id: control
    property bool primaryAction: false
    font.pixelSize: 14
    padding: 10
    leftPadding: 16
    rightPadding: 16
    implicitWidth: Math.max(76, contentItem.implicitWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? "#a8abb2" : control.primaryAction ? "white" : "#303133"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 6
        color: !control.enabled ? "#f5f7fa" : control.primaryAction
               ? (control.down ? "#337ecc" : control.hovered ? "#66b1ff" : "#409eff")
               : (control.down ? "#d9ecff" : control.hovered ? "#ecf5ff" : "white")
        border.color: !control.enabled ? "#ebeef5" : control.primaryAction || control.activeFocus ? "#409eff" : "#dcdfe6"
    }
}
