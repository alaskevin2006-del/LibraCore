import QtQuick
import "../admin" as Admin

Item {
    property alias autoDismiss: notice.autoDismiss
    implicitHeight: notice.visible ? notice.implicitHeight + 32 : 0

    // 更新操作提示和成功状态
    function show(text, success = false) {
        notice.message = ""
        notice.success = success
        notice.message = text
    }

    // 在窗口底部展示提示
    Admin.Tips {
        id: notice
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(0, Math.min(1100, parent.width - 48))
        y: 8
        // 关闭后清空提示文字
        onDismissed: message = ""
    }
}
