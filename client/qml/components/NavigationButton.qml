import QtQuick
import QtQuick.Controls

// 一个导航按钮的样式。外部只需设置文字、是否选中、点击后做什么。
Button {
    id: button
    // 记录当前导航项是否选中
    property bool selected: false
    implicitWidth: 100
    font.pixelSize: 15

    // 显示导航项文字
    contentItem: Text {
        text: button.text
        font: button.font
        color: button.selected ? "#fff9e9" : "#d9e6dc"
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    background: Rectangle {
        color: button.hovered ? "#305e4d" : "transparent"

        // 只有被选中的按钮才显示底部金线。
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: "#e3c58d"
            visible: button.selected
        }
    }
}
