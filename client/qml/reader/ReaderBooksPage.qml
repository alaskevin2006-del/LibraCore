import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import LibraCore.Network 1.0

Page {
    id: readerBooksPage
    // 发送完整图书数据，页面跳转交给 ReaderHome。
    signal bookRequested(var book)

    // 页面创建完成后，显示全部图书
    Component.onCompleted: {
        searchBooks("")
        categoryApi.search("", 1, 100)
    }

    // 左右布局：左侧固定宽度，右侧使用剩余空间。
    background: Rectangle { color: "#f5f6f8" }
    RowLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 20

<<<<<<< HEAD
        // 分类可滚动，避免分类较多时挤出搜索区域。
=======
        // 侧栏只随内容变高，不再拉成长条；具体分类等接口确认后再添加。
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
        Rectangle {
            Layout.preferredWidth: 220
            Layout.preferredHeight: sidebarContent.implicitHeight + 40
            Layout.alignment: Qt.AlignTop
            radius: 16
            color: "white"
            border.color: "#f0f1f4"

            ColumnLayout {
                id: sidebarContent
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 20
                spacing: 12

                Label {
                    text: "···  内容分类"
                    font.pixelSize: 14
                    font.bold: true
                    color: "#303b4c"
                    Layout.alignment: Qt.AlignHCenter
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    implicitHeight: 1
                    color: "#f0f1f4"
                }
<<<<<<< HEAD
                ScrollView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(categoryColumn.implicitHeight, 260)
                    clip: true
                    Column {
                        id: categoryColumn
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: [""].concat(readerBooksPage.categories)
                            delegate: Button {
                                id: categoryButton
                                required property string modelData
                                width: categoryColumn.width
                                height: 36
                                text: modelData === "" ? "全部" : modelData
                                readonly property bool selected: readerBooksPage.activeCategory === modelData
                                contentItem: Text {
                                    text: categoryButton.text
                                    color: categoryButton.selected ? "white" : "#626e7f"
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    verticalAlignment: Text.AlignVCenter
                                    leftPadding: 12
                                }
                                background: Rectangle {
                                    radius: 8
                                    color: categoryButton.selected ? "#293749" : categoryButton.hovered ? "#edf1f6" : "transparent"
                                }
                                onClicked: {
                                    readerBooksPage.activeCategory = modelData
                                    readerBooksPage.searchBooks(searchInput.text.trim())
                                }
                            }
                        }
                    }
                }
                Label {
                    visible: categoryApi.error !== ""
                    text: "分类加载失败"
                    color: "#c45656"
                }
                Button {
                    visible: categoryApi.error !== ""
                    text: "重试分类"
                    onClicked: { readerBooksPage.categories = []; categoryApi.search("", 1, 100) }
=======
                Button {
                    id: allButton
                    text: "全部"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    // contentItem 控制文字，background 控制圆角和底色。
                    contentItem: Text {
                        text: allButton.text
                        color: "white"
                        font.pixelSize: 12
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 12
                    }
                    background: Rectangle {
                        radius: 8
                        color: allButton.hovered ? "#35465c" : "#293749"
                        border.color: "#233044"
                    }
                    onClicked: {
                        searchInput.text = ""
                        readerBooksPage.searchBooks("")
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: "更多分类暂未接入"
                    font.pixelSize: 11
                    color: "#a0a7b3"
                    wrapMode: Text.Wrap
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
                }
                TextField {
                    id: searchInput
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    Layout.topMargin: 8
                    placeholderText: "输入书名或 ISBN"
                    font.pixelSize: 12
                    color: "#303b4c"
                    placeholderTextColor: "#a0a7b3"
                    leftPadding: 12
                    rightPadding: 12
                    background: Rectangle {
                        radius: 8
                        color: "#f6f8fa"
                        border.color: searchInput.activeFocus ? "#2999d5" : "#e4e8ef"
                    }
                    onAccepted: readerBooksPage.searchBooks(text.trim())
                }
                Button {
                    id: searchButton
                    text: "搜索"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    contentItem: Text {
                        text: searchButton.text
                        color: "white"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 8
                        color: searchButton.down ? "#2186ba" : searchButton.hovered ? "#3aa5de" : "#2999d5"
                    }
                    onClicked: readerBooksPage.searchBooks(searchInput.text.trim())
                }
                Button {
                    id: resetButton
                    text: "←  重置"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    contentItem: Text {
                        text: resetButton.text
                        color: "#626e7f"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 8
                        color: resetButton.hovered ? "#edf1f6" : "#f6f8fa"
                        border.color: "#e4e8ef"
                    }
                    onClicked: {
<<<<<<< HEAD
                        readerBooksPage.activeCategory = ""
=======
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
                        searchInput.text = ""
                        readerBooksPage.searchBooks("")
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: "white"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "图书列表"; font.pixelSize: 20; font.bold: true; color: "#303b4c" }
                    Item { Layout.fillWidth: true }
                    Label {
                        text: "本页 " + visibleBooks.count + " 本"
                        color: "#909399"
                        visible: !booksApi.loading && booksApi.error.length === 0
                    }
                }
                BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: booksApi.loading
                    visible: running
                }
                Label {
                    Layout.fillWidth: true
                    visible: booksApi.error.length > 0
                    text: booksApi.error
                    color: "#c45656"
                    wrapMode: Text.Wrap
                }
                Button {
                    visible: booksApi.error.length > 0
                    text: "重试"
                    onClicked: readerBooksPage.searchBooks(activeKeyword, currentPage)
                }
                // 使用真实查询结果生成封面卡片；空列表提示由网格内部显示。
                BookGridView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !booksApi.loading && booksApi.error.length === 0
                    bookModel: visibleBooks
                    onBookClicked: function(index) {
                        let book = visibleBooks.get(index)
                        // 复制当前模型项的数据，详情页不依赖列表模型对象的生命周期。
                        let detail = {}
                        for (let key in book)
                            detail[key] = book[key]
                        readerBooksPage.bookRequested(detail)
                    }
                }
                // 加载或出错时也撑开内容区，把分页保留在底部。
                Item {
                    Layout.fillHeight: true
                    visible: booksApi.loading || booksApi.error.length > 0
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Button {
                        text: "上一页"
                        enabled: !booksApi.loading && booksApi.error.length === 0 && currentPage > 1
                        onClicked: readerBooksPage.searchBooks(activeKeyword, currentPage - 1)
                    }
                    Label { text: currentPage + " / " + totalPages }
                    Button {
                        text: "下一页"
                        enabled: !booksApi.loading && booksApi.error.length === 0 && currentPage < totalPages
                        onClicked: readerBooksPage.searchBooks(activeKeyword, currentPage + 1)
                    }
                }
            }
        }
    }

    property string activeCategory: ""
    property var categories: []
    // 分类来自完整馆藏分页，不受当前关键词或分类筛选影响。
    BookService {
        id: categoryApi
        onBooksReceived: function(books, meta) {
            let values = readerBooksPage.categories.slice()
            for (let book of books) {
                if (typeof book.category === "string" && book.category.trim() !== ""
                        && values.indexOf(book.category) < 0) values.push(book.category)
            }
            values.sort((a, b) => a.localeCompare(b))
            readerBooksPage.categories = values
            if (meta.page < meta.total_pages) {
                categoryNext.pageNumber = meta.page + 1
                categoryNext.start()
            }
        }
    }
    Timer {
        id: categoryNext
        property int pageNumber: 1
        interval: 1
        onTriggered: categoryApi.search("", pageNumber, 100)
    }
    property int currentPage: 1
    property int totalPages: 0
    property string activeKeyword: ""
    ListModel { id: visibleBooks }
    BookService {
        id: booksApi
        onBooksReceived: function(books, meta) {
            visibleBooks.clear()
            for (let book of books) visibleBooks.append(book)
            readerBooksPage.currentPage = meta.page
            readerBooksPage.totalPages = meta.total_pages
        }
    }
    function searchBooks(keyword, page = 1) {
        activeKeyword = keyword
        visibleBooks.clear()
<<<<<<< HEAD
        booksApi.search(keyword, page, 20, activeCategory)
=======
        booksApi.search(keyword, page, 20)
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
    }
}
