import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 列表
Label {
    id: cell
    required property real column_width
    Layout.minimumWidth: cell.column_width
    Layout.preferredWidth: cell.column_width
    Layout.maximumWidth: cell.column_width
    elide: Text.ElideRight
}
