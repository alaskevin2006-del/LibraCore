import QtQuick
import QtQuick.Controls.Basic

// 管理员通用弹窗外观：业务内容、按钮及提交逻辑由调用页面提供。
Dialog {
    id: control
    modal: true
    padding: 20
    spacing: 12
    font.pixelSize: 14
    palette.windowText: "#303133"
    palette.text: "#303133"
    palette.base: "white"
    palette.highlight: "#2596ca"
    palette.highlightedText: "white"

    background: Rectangle {
        implicitWidth: 320
        implicitHeight: 160
        radius: 12
        color: "white"
        border.color: "#ebeef5"
    }
    header: Label {
        text: control.title
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: "#303133"
        font.pixelSize: 21
        font.bold: true
        padding: 20
        bottomPadding: 8
        background: Rectangle { color: "transparent" }
    }
    // 使用默认确认/取消的页面仍沿用 Dialog 原有信号。
    footer: DialogButtonBox {
        visible: count > 0
        alignment: Qt.AlignRight
        padding: 12
        background: Rectangle { color: "transparent" }
        delegate: AdminButton {
            primaryAction: DialogButtonBox.buttonRole === DialogButtonBox.AcceptRole
        }
    }
    onOpened: {
        let okButton = standardButton(Dialog.Ok)
        let cancelButton = standardButton(Dialog.Cancel)
        let closeButton = standardButton(Dialog.Close)
        if (okButton) okButton.text = "确定"
        if (cancelButton) cancelButton.text = "取消"
        if (closeButton) closeButton.text = "关闭"
    }
    Overlay.modal: Rectangle { color: "#66000000" }
}
