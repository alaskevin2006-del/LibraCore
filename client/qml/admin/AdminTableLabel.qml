import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Label {
    id: cell

    required property real columnWidth

    Layout.minimumWidth: cell.columnWidth
    Layout.preferredWidth: cell.columnWidth
    Layout.maximumWidth: cell.columnWidth
    elide: Text.ElideRight
}
