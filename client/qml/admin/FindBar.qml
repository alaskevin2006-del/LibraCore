pragma ComponentBehavior: Bound
import QtQuick.Layouts
import "../components"

BookSearchBar {
    id: find_bar

    property bool fill_height: true

    spacing: 8
    inputField: AdminField {
        Layout.fillWidth: true
        Layout.fillHeight: find_bar.fill_height
        maximumLength: 100
    }
    actionButton: AdminButton {
        text: "搜索"
        main_button: true
        Layout.fillHeight: find_bar.fill_height
    }
}
// 这里的 inputField 和 actionButton 都是 BookSearchBar 提供的属性
