import QtQuick
import QtQuick.Controls

// 一个导航按钮的样式。外部只需设置文字、是否选中、点击后做什么。
Button {
    id: button
    property bool selected: false
    implicitWidth: 100
    font.pixelSize: 14

    contentItem: Text {
        text: button.text
        font: button.font
        color: button.selected ? "#409eff" : "#606266"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        color: button.hovered ? "#f5f7fa" : "transparent"

        // 只有被选中的按钮才显示底部蓝线。
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: "#409eff"
            visible: button.selected
        }
    }
}
