pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Templates as Templates

RowLayout {
    id: root

    default property alias filters: filterRow.data
    property alias keyword: root.inputField.text
    property alias placeholderText: root.inputField.placeholderText

    signal searchRequested(string keyword)

    spacing: 10
    children: [root.inputField, filterRow, root.actionButton]

    // 调用页可以换用自己的输入框和按钮，回车和点击共用提交逻辑。
    property Templates.TextField inputField: TextField {
        Layout.fillWidth: true
<<<<<<< HEAD
        placeholderText: "请输入书名或 ISBN"
=======
        placeholderText: "搜索书名、作者或 ISBN"

        // 按回车搜索
        onAccepted: root.searchRequested(text.trim())
>>>>>>> dhw
    }
    property Templates.Button actionButton: Button {
        text: "查询"
    }
<<<<<<< HEAD
    property RowLayout filterLayout: RowLayout {
        id: filterRow
        spacing: root.spacing
        Layout.fillHeight: true
        visible: children.length > 0
    }

    property Connections inputListener: Connections {
        target: root.inputField
        function onAccepted() { root.submitSearch() }
    }
    property Connections buttonListener: Connections {
        target: root.actionButton
        function onClicked() { root.submitSearch() }
    }

    function submitSearch() {
        if (enabled)
            searchRequested(keyword.trim())
    }
=======
>>>>>>> dhw
}
