pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    property var favoriteStore: null
    property string keyword: ""
    property int currentPage: 1
    readonly property int totalPages: Math.max(1, Math.ceil(filteredBooks.length / 6))
    onTotalPagesChanged: currentPage = Math.min(currentPage, totalPages)
    readonly property var books: favoriteStore ? favoriteStore.books : []
    readonly property var filteredBooks: books.filter(function(book) {
        let query = keyword.trim().toLowerCase()
        return String(book.title || "").toLowerCase().includes(query)
    })

    // 和大厅一样，用 ListModel 把当前页图书交给公共网格。
    ListModel { id: visibleBooks }
    function updateVisibleBooks() {
        visibleBooks.clear()
        let pageBooks = filteredBooks.slice((currentPage - 1) * 6, currentPage * 6)
        for (let book of pageBooks)
            visibleBooks.append({ bookTitle: String(book.title || book.bookTitle || "暂无书名") })
    }
    onFilteredBooksChanged: updateVisibleBooks()
    onCurrentPageChanged: updateVisibleBooks()
    Component.onCompleted: updateVisibleBooks()

    signal bookRequested(var book)
    background: Rectangle { color: "#f6f8f3" }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 16
        Label { text: "读者服务 / 我的收藏"; color: "#62736b"; font.pixelSize: 12 }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 130
            radius: 12
            color: "#e2ede1"
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 12
                Label { Layout.alignment: Qt.AlignHCenter; text: "我的收藏"; font.pixelSize: 27; color: "#203f36"; font.family: "SimSun"; font.bold: true }
                Label { text: "把喜欢的故事，留在触手可及的地方。"; font.pixelSize: 12; color: "#62736b" }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: searchPanel.implicitHeight + 40
            radius: 12
            color: "#fffefa"
            ColumnLayout {
                id: searchPanel
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    TextField {
                        id: searchInput
                        Layout.preferredWidth: Math.min(300, root.width * 0.5)
                        Layout.preferredHeight: 34
                        placeholderText: "输入书名，寻找下一本好书"
                        font.pixelSize: 12
                        color: "#203f36"
                        placeholderTextColor: "#62736b"
                        leftPadding: 12
                        background: Rectangle { radius: 6; color: "#fffefa"; border.color: searchInput.activeFocus ? "#305e4d" : "#dce6da" }
                        onAccepted: { root.keyword = text; root.currentPage = 1 }
                    }
                    Button {
                        id: searchButton
                        text: "搜索"
                        Layout.preferredWidth: 57
                        Layout.preferredHeight: 34
                        contentItem: Text { text: searchButton.text; color: "#fffefa"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: searchButton.down ? "#214637" : searchButton.hovered ? "#467961" : "#305e4d" }
                        onClicked: { root.keyword = searchInput.text; root.currentPage = 1 }
                    }
                    Button {
                        id: resetButton
                        text: "重置"
                        Layout.preferredWidth: 57
                        Layout.preferredHeight: 34
                        contentItem: Text { text: resetButton.text; color: "#203f36"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: resetButton.hovered ? "#e2ede1" : "#fffefa"; border.color: "#dce6da" }
                        onClicked: { searchInput.clear(); root.keyword = ""; root.currentPage = 1 }
                    }
                }
                Label { text: "共 " + root.filteredBooks.length + " 本图书"; color: "#62736b"; font.pixelSize: 12 }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Label { text: "已收藏图书"; font.pixelSize: 17; color: "#203f36" }
            Item { Layout.fillWidth: true }
            Label { text: "第 " + root.currentPage + " 页"; color: "#62736b"; font.pixelSize: 12 }
        }
        BookGridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            bookModel: visibleBooks
            onBookClicked: function(index) {
                root.bookRequested(root.filteredBooks[(root.currentPage - 1) * 6 + index])
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Button { text: "上一页"; enabled: root.currentPage > 1; onClicked: { root.currentPage-- } }
            Label { text: root.currentPage + " / " + root.totalPages }
            Button { text: "下一页"; enabled: root.currentPage < root.totalPages; onClicked: { root.currentPage++ } }
        }

    }
}
