import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    property var book: ({})
    property bool previewMode: false
    property bool submitting: false
    title: "确认借阅"
    modal: true
    width: Math.min(440, parent.width - 32)
    anchors.centerIn: parent
    background: Rectangle { color: "#fffefa"; radius: 12; border.color: "#dce6da" }
    contentItem: ColumnLayout {
        spacing: 16
        Label { Layout.fillWidth: true; text: "即将借阅：《" + (root.book.title || "暂无书名") + "》"; textFormat: Text.PlainText; wrapMode: Text.Wrap; font.pixelSize: 16 }
        Label { Layout.fillWidth: true; text: "作者：" + (root.book.author || "暂无作者"); textFormat: Text.PlainText; wrapMode: Text.Wrap }
        Label { text: "当前可借：" + (root.book.available_copies || 0) + " 本" }

    }
    footer: DialogButtonBox {
        Button { text: "取消"; DialogButtonBox.buttonRole: DialogButtonBox.RejectRole }
        Button {
            id: confirmButton
            text: root.previewMode ? "确认模拟借阅" : "确认借阅"
            enabled: !root.submitting && Number(root.book.available_copies) > 0
            DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            contentItem: Text { text: confirmButton.text; color: "#fffefa"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            background: Rectangle { radius: 8; color: confirmButton.enabled ? "#305e4d" : "#91ac9a" }
        }
    }
}
