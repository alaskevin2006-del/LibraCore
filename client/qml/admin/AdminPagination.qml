pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

RowLayout {
    id: pagination

    required property int currentPage
    required property int totalPages
    property bool ready: true
    property string summary: ""

    signal pageRequested(int pageNumber)

    AdminButton {
        text: "上一页"
        enabled: pagination.currentPage > 1
        onClicked: pagination.pageRequested(pagination.currentPage - 1)
    }
    Label {
        text: !pagination.ready ? "—"
              : pagination.totalPages === 0 ? "0 / 0"
              : pagination.currentPage + " / " + pagination.totalPages
    }
    AdminButton {
        text: "下一页"
        enabled: pagination.currentPage < pagination.totalPages
        onClicked: pagination.pageRequested(pagination.currentPage + 1)
    }
    Label {
        visible: text !== ""
        text: pagination.summary
        Layout.fillWidth: true
    }
}
