import QtQuick
import QtQuick.Controls.Basic

// 统一弹窗外观，页面可以放自己的表单和按钮。
Dialog {
    id: control
    modal: true
    padding: 20
    spacing: 12
    font.pixelSize: 14
    palette.window: "#f6f8f3"
    palette.button: "#eef3eb"
    palette.buttonText: "#305e4d"
    palette.windowText: "#203f36"
    palette.text: "#203f36"
    palette.base: "#fffefa"
    palette.highlight: "#305e4d"
    palette.highlightedText: "#fffefa"

    background: Rectangle {
        implicitWidth: 320
        implicitHeight: 160
        radius: 12
        color: "#fffefa"
        border.color: "#dce6da"
    }
    header: Label {
        text: control.title
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: "#203f36"
        font.family: "SimSun"
        font.pixelSize: 21
        font.bold: true
        padding: 20
        bottomPadding: 8
        background: Rectangle { color: "transparent" }
    }
    footer: DialogButtonBox {
        visible: count > 0
        alignment: Qt.AlignRight
        padding: 12
        background: Rectangle { color: "transparent" }
        delegate: AdminButton {
            main_button: DialogButtonBox.buttonRole === DialogButtonBox.AcceptRole
        }
    }
    onOpened: {
        const confirm_button = standardButton(Dialog.Ok)
        if (confirm_button) confirm_button.text = "确定"
        const cancel_button = standardButton(Dialog.Cancel)
        if (cancel_button) cancel_button.text = "取消"
        const close_button = standardButton(Dialog.Close)
        if (close_button) close_button.text = "关闭"
    }
    Overlay.modal: Rectangle { color: "#66000000" }
}
