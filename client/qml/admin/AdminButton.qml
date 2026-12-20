import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control
    property bool main_button: false
    property bool red_button: false
    font.pixelSize: 14
    padding: 10
    leftPadding: 16
    rightPadding: 16
    implicitWidth: Math.max(76, contentItem.implicitWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(36, contentItem.implicitHeight + topPadding + bottomPadding)
    contentItem: Text {
        text: control.text
        font: control.font
        color: !control.enabled ? "#a8abb2" : control.red_button ? "#c45656" : control.main_button ? "white" : "#303133"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 6
        color: !control.enabled ? "#f5f7fa" : control.red_button
               ? (control.down ? "#f8d7d7" : control.hovered ? "#fef0f0" : "white")
               : control.main_button
               ? (control.down ? "#187eae" : control.hovered ? "#45abd7" : "#2596ca")
               : (control.down ? "#d9ecff" : control.hovered ? "#ecf5ff" : "white")
        border.color: !control.enabled ? "#ebeef5" : control.red_button ? "#e6b8b8" : control.main_button || control.activeFocus ? "#2596ca" : "#dcdfe6"
    }
}
