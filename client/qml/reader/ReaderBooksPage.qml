import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import LibraCore.Network 1.0

Page {
    id: readerBooksPage
    // 发送完整图书数据，页面跳转交给 ReaderHome。
    signal bookRequested(var book)
    signal refreshRequested()

    // 页面创建完成后，显示全部图书
    Component.onCompleted: {
        searchBooks("")
        categoryApi.search("", 1, 100)
    }

    // 左右布局：左侧固定宽度，右侧使用剩余空间。
    background: Rectangle { color: "#f6f8f3" }
    RowLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 20

        // 分类可滚动，避免分类较多时挤出搜索区域。
        Rectangle {
            Layout.preferredWidth: 220
            Layout.preferredHeight: sidebarContent.implicitHeight + 40
            Layout.alignment: Qt.AlignTop
            radius: 16
            color: "#fffefa"
            border.color: "#dce6da"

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
                    font.family: "SimSun"
                    font.bold: true
                    color: "#203f36"
                    Layout.alignment: Qt.AlignHCenter
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    implicitHeight: 1
                    color: "#dce6da"
                }
                // 按分类筛选图书
                ScrollView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(categoryColumn.implicitHeight, 260, Math.max(48, readerBooksPage.height - 325))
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
                                    color: categoryButton.selected ? "#fffefa" : "#536b60"
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    verticalAlignment: Text.AlignVCenter
                                    leftPadding: 12
                                }
                                background: Rectangle {
                                    radius: 8
                                    color: categoryButton.selected ? "#305e4d" : categoryButton.hovered ? "#e2ede1" : "transparent"
                                }
                                onClicked: {
                                    readerBooksPage.activeCategory = modelData
                                    readerBooksPage.searchBooks(searchInput.text.trim())
                                }
                            }
                        }
                    }
                }
                // 提示分类加载失败并提供重试
                Label {
                    visible: categoryApi.error !== ""
                    text: "分类加载失败"
                    color: "#c45656"
                }
                Button {
                    visible: categoryApi.error !== ""
                    text: "重试分类"
                    onClicked: { readerBooksPage.categories = []; categoryApi.search("", 1, 100) }
                }
                // 输入关键词，回车搜索
                TextField {
                    id: searchInput
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    Layout.topMargin: 8
                    placeholderText: "搜索书名、作者或 ISBN"
                    font.pixelSize: 12
                    color: "#203f36"
                    placeholderTextColor: "#62736b"
                    leftPadding: 12
                    rightPadding: 12
                    background: Rectangle {
                        radius: 8
                        color: "#f6f8f3"
                        border.color: searchInput.activeFocus ? "#305e4d" : "#dce6da"
                    }
                    onAccepted: readerBooksPage.searchBooks(text.trim())
                }
                // 提交关键词搜索
                Button {
                    id: searchButton
                    text: "搜索"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    contentItem: Text {
                        text: searchButton.text
                        color: "#fffefa"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 8
                        color: searchButton.down ? "#214637" : searchButton.hovered ? "#467961" : "#305e4d"
                    }
                    onClicked: readerBooksPage.searchBooks(searchInput.text.trim())
                }
                // 重置搜索条件
                Button {
                    id: resetButton
                    text: "←  重置"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    contentItem: Text {
                        text: resetButton.text
                        color: "#536b60"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 8
                        color: resetButton.hovered ? "#e2ede1" : "#f6f8f3"
                        border.color: "#dce6da"
                    }
                    onClicked: {
                        readerBooksPage.activeCategory = ""
                        searchInput.text = ""
                        readerBooksPage.searchBooks("")
                    }
                }
                // 重新加载图书和分类
                Button {
                    id: refreshButton
                    enabled: !booksApi.loading && !categoryApi.loading && !nextBatch.running && !categoryNext.running
                    text: enabled ? "刷新" : "正在加载…"
                    Layout.fillWidth: true
                    Layout.preferredHeight: resetButton.Layout.preferredHeight
                    contentItem: Text {
                        text: refreshButton.text
                        color: "#536b60"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 8
                        color: refreshButton.hovered ? "#e2ede1" : "#f6f8f3"
                        border.color: "#dce6da"
                    }
                    onClicked: {
                        readerBooksPage.refreshRequested()
                        readerBooksPage.searchBooks(readerBooksPage.activeKeyword)
                        readerBooksPage.categories = []
                        categoryApi.search("", 1, 100)
                    }
                }
            }
        }

        // 显示图书查询结果
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: "#fffefa"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                // 显示当前已加载的图书数量
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "图书列表"; font.pixelSize: 27; font.family: "SimSun"; font.bold: true; color: "#203f36" }
                    Item { Layout.fillWidth: true }
                    Label {
                        text: "共 " + visibleBooks.count + " 本"
                        color: "#62736b"
                        visible: visibleBooks.count > 0 || (!booksApi.loading && booksApi.error.length === 0)
                    }
                }
                // 首次加载时显示进度
                BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: booksApi.loading && visibleBooks.count === 0
                    visible: running
                }
                // 显示查询错误并允许重试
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
                    onClicked: loadBatch()
                }
                // 使用真实查询结果生成封面卡片；空列表提示由网格内部显示。
                BookGridView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: visibleBooks.count > 0 || (!booksApi.loading && booksApi.error.length === 0)
                    bookModel: visibleBooks
                    // 按网格索引取出图书，通知父页面打开详情
                    onBookClicked: function(index) {
                        let book = visibleBooks.get(index)
                        // 复制当前模型项的数据，详情页不依赖列表模型对象的生命周期。
                        let detail = {}
                        for (let key in book)
                            detail[key] = book[key]
                        readerBooksPage.bookRequested(detail)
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
        // 从每页图书中提取分类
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
    // 继续加载下一页分类数据
    Timer {
        id: categoryNext
        property int pageNumber: 1
        interval: 1
        onTriggered: categoryApi.search("", pageNumber, 100)
    }
    // 保存当前搜索条件和结果模型
    property int nextPage: 1
    property string activeKeyword: ""
    ListModel { id: visibleBooks }
    // 在查询页叠加助手面板
    AiAssistant {
        anchors.fill: parent
        z: 10
    }
    // 接收搜索结果，逐页追加到图书网格
    BookService {
        id: booksApi
        onBooksReceived: function(books, meta) {
            // 旧书允许缺少出版信息。ListModel 的同一列需要保持相同类型。
            for (let book of books) {
                visibleBooks.append(Object.assign({}, book, {
                    publisher: book.publisher || "",
                    published_on: book.published_on || "",
                    category: book.category || "",
                    description: book.description || ""
                }))
            }
            if (meta.page < meta.total_pages) {
                readerBooksPage.nextPage = meta.page + 1
                nextBatch.start()
            }
        }
    }
    // 延迟到下一轮事件循环加载下一页
    Timer {
        id: nextBatch
        interval: 0
        onTriggered: readerBooksPage.loadBatch()
    }
    // 按关键词、分类和页码查询图书
    function loadBatch() {
        booksApi.search(activeKeyword, nextPage, 100, activeCategory)
    }
    // 清空旧结果，从第一页重新搜索
    function searchBooks(keyword) {
        nextBatch.stop()
        activeKeyword = keyword
        nextPage = 1
        visibleBooks.clear()
        loadBatch()
    }
}
