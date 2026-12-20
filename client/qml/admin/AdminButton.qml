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
        color: {
            if (!control.enabled) return "#899b90"
            if (control.red_button) return "#c45656"
            if (control.main_button) return "#fffefa"
            return "#536b60"
        }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 8
        color: {
            if (!control.enabled) return "#eef3eb"
            if (control.red_button) {
                if (control.down) return "#f8d7d7"
                if (control.hovered) return "#fef0f0"
                return "#fffefa"
            }
            if (control.main_button) {
                if (control.down) return "#214637"
                if (control.hovered) return "#467961"
                return "#305e4d"
            }
            if (control.down || control.hovered) return "#e2ede1"
            return "#f6f8f3"
        }
        border.color: {
            if (!control.enabled) return "#dce6da"
            if (control.red_button) return "#e6b8b8"
            if (control.main_button || control.activeFocus) return "#305e4d"
            return "#dce6da"
        }
    }
}
