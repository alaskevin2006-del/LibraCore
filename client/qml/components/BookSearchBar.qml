pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Templates as Templates

RowLayout {
    id: root

    default property alias filters: filterRow.data
    // 向外提供关键词和占位提示
    property alias keyword: root.inputField.text
    property alias placeholderText: root.inputField.placeholderText

    signal searchRequested(string keyword)

    spacing: 10
    children: [root.inputField, filterRow, root.actionButton]

    // 调用页可以换用自己的输入框和按钮，回车和点击共用提交逻辑。
    property Templates.TextField inputField: TextField {
        Layout.fillWidth: true
        placeholderText: "搜索书名、作者或 ISBN"

        // 按回车搜索
        onAccepted: root.searchRequested(text.trim())
    }
    // 配置搜索按钮
    property Templates.Button actionButton: Button {
        text: "查询"
    }
    // 放置附加筛选控件
    property RowLayout filterLayout: RowLayout {
        id: filterRow
        spacing: root.spacing
        Layout.fillHeight: true
        visible: children.length > 0
    }

    // 监听输入框回车
    property Connections inputListener: Connections {
        target: root.inputField
        function onAccepted() { root.submitSearch() }
    }
    // 监听搜索按钮点击
    property Connections buttonListener: Connections {
        target: root.actionButton
        function onClicked() { root.submitSearch() }
    }

    // 统一提交搜索关键词
    function submitSearch() {
        if (enabled)
            searchRequested(keyword.trim())
    }
}
