import QtQuick
import "../admin" as Admin

Item {
    implicitHeight: notice.visible ? notice.implicitHeight + 32 : 0

    function show(text, success = false) {
        notice.message = ""
        notice.success = success
        notice.message = text
    }

    Admin.Tips {
        id: notice
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(0, Math.min(1100, parent.width - 48))
        y: 8
        onDismissed: message = ""
    }
}
