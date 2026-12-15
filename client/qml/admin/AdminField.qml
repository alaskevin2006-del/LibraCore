import QtQuick
import QtQuick.Controls.Basic

// 管理端通用单行输入框
TextField {
    id: field
    font.pixelSize: 14
    color: enabled ? "#303133" : "#a8abb2"
    placeholderTextColor: "#909399"
    selectionColor: "#409eff"
    selectedTextColor: "white"
    padding: 10
    background: Rectangle {
        implicitWidth: 160
        implicitHeight: 38
        radius: 6
        color: field.enabled && !field.readOnly ? "white" : "#f5f7fa"
        border.color: field.activeFocus ? "#409eff" : "#dcdfe6"
    }
}
