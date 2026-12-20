import QtQuick
import QtQuick.Controls.Basic

TextField {
    id: field
    font.pixelSize: 14
    color: enabled ? "#203f36" : "#899b90"
    placeholderTextColor: "#62736b"
    selectionColor: "#305e4d"
    selectedTextColor: "#fffefa"
    padding: 10
    background: Rectangle {
        implicitWidth: 160
        implicitHeight: 38
        radius: 8
        color: field.enabled && !field.readOnly ? "#f6f8f3" : "#eef3eb"
        border.color: field.activeFocus ? "#305e4d" : "#dce6da"
    }
}
