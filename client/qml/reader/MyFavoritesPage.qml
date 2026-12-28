pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    // 读取共享收藏列表
    property var favoriteStore: null
    property string keyword: ""
    readonly property var books: favoriteStore ? favoriteStore.books : []
    // 按关键词筛选收藏
    readonly property var filteredBooks: books.filter(function(book) {
        const query = keyword.trim().toLowerCase()
        return [book.title || book.bookTitle, book.author, book.isbn].some(
            value => String(value || "").toLowerCase().includes(query))
    })

    // 网格支持垂直滚动，直接展示全部筛选结果。
    ListModel { id: visibleBooks }
    // 将筛选结果同步到网格模型
    function updateVisibleBooks() {
        visibleBooks.clear()
        for (let book of filteredBooks)
            visibleBooks.append({
                bookTitle: String(book.title || book.bookTitle || "暂无书名"),
                cover_url: String(book.cover_url || "")
            })
    }
    // 初始化网格并监听筛选结果变化
    onFilteredBooksChanged: updateVisibleBooks()
    Component.onCompleted: updateVisibleBooks()

    signal bookRequested(var book)
    background: Rectangle { color: "#f6f8f3" }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 16
        // 刷新收藏列表
        Button {
            text: root.favoriteStore && root.favoriteStore.refreshing ? "正在加载…" : "刷新收藏记录"
            enabled: !!root.favoriteStore && !root.favoriteStore.refreshing
            onClicked: root.favoriteStore.refresh()
        }
        // 显示收藏加载状态
        Label {
            text: root.favoriteStore ? root.favoriteStore.refreshError : ""
            visible: text !== ""
            color: "#ac3434"
        }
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
                // 搜索收藏并支持清空关键词
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    TextField {
                        id: searchInput
                        Layout.preferredWidth: Math.min(300, root.width * 0.5)
                        Layout.preferredHeight: 34
                        placeholderText: "输入书名、作者或 ISBN"
                        font.pixelSize: 12
                        color: "#203f36"
                        placeholderTextColor: "#62736b"
                        leftPadding: 12
                        background: Rectangle { radius: 6; color: "#fffefa"; border.color: searchInput.activeFocus ? "#305e4d" : "#dce6da" }
                        onAccepted: root.keyword = text
                    }
                    Button {
                        id: searchButton
                        text: "搜索"
                        Layout.preferredWidth: 57
                        Layout.preferredHeight: 34
                        contentItem: Text { text: searchButton.text; color: "#fffefa"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: searchButton.down ? "#214637" : searchButton.hovered ? "#467961" : "#305e4d" }
                        onClicked: root.keyword = searchInput.text
                    }
                    Button {
                        id: resetButton
                        text: "重置"
                        Layout.preferredWidth: 57
                        Layout.preferredHeight: 34
                        contentItem: Text { text: resetButton.text; color: "#203f36"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: resetButton.hovered ? "#e2ede1" : "#fffefa"; border.color: "#dce6da" }
                        onClicked: { searchInput.clear(); root.keyword = "" }
                    }
                }
                // 统计匹配的收藏数量
                Label { text: "共 " + root.filteredBooks.length + " 本图书"; color: "#62736b"; font.pixelSize: 12 }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Label { text: "已收藏图书"; font.pixelSize: 17; color: "#203f36" }
        }
        // 展示收藏图书，点击后打开详情
        BookGridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            bookModel: visibleBooks
            onBookClicked: function(index) {
                root.bookRequested(root.filteredBooks[index])
            }
        }

    }
}
