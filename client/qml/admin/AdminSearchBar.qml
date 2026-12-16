pragma ComponentBehavior: Bound
import QtQuick.Layouts
import "../components"

BookSearchBar {
    id: searchBar

    property bool fillControlsHeight: true

    spacing: 8
    inputField: AdminField {
        Layout.fillWidth: true
        Layout.fillHeight: searchBar.fillControlsHeight
        maximumLength: 100
    }
    actionButton: AdminButton {
        text: "搜索"
        primaryAction: true
        Layout.fillHeight: searchBar.fillControlsHeight
    }
}
