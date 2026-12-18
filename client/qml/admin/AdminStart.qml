pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page { // 首页页面
    id: page
    signal go_section(string section) // 切花页面信号发通知给其他对象（外层页面可监听）
    // 三个卡片的数据文字
    property string book_count: "—"
    property string reader_count: "—"
    property string loan_count: "—"
    // 三个卡片两个图的状态说明文字
    property string book_message: ""
    property string reader_message: ""
    property string loan_message: ""
    property string kind_message: ""
    property string loan_chart_message: ""

    property string reader_request: "" // 保存读者查询的网络请求id ***
    property string loan_request: "" // 保存借阅统计的网络请求id
    property bool book_loading: false
    property int book_page: 1 // 当前正在查询的图书页码
    property int book_total: -1
    property var book_rows: [] // 保存已经获取的全部图书明细
    property var kind_rows: [] // 保存分类统计图的数据
    property var loan_chart_rows: [] // 保存借阅统计图的数据
    readonly property bool loading: book_loading || reader_request !== "" || loan_request !== ""
    background: null

    function error_text(result) { // 错误处理函数，接收网络请求结果result
        if (result.status === 401) return "需要管理员登录"
        if (result.status === 403) return "没有查询权限"
        return result.message || "未取得有效数据"
    }

    function add_count(groups, key, label) { // 按分类计数
        for (let i = 0; i < groups.length; i++) {
            if (groups[i].key === key) {
                groups[i].value++
                return
            }
        }
        groups.push({ key: key, label: label, value: 1 }) // 未找到则新建分类
    }

    function reload_data() { // 刷新数据
        if (loading) return
        book_count = "—"
        reader_count = "—"
        loan_count = "—"
        book_message = "正在查询"
        reader_message = "正在查询"
        loan_message = "正在查询"
        kind_message = "正在读取分页数据…"
        loan_chart_message = "正在读取借阅统计…"
        book_rows = []
        kind_rows = []
        loan_chart_rows = []
        book_page = 1
        book_total = -1
        book_loading = true

        //异步请求
        book_search.search("", 1, 100) // 发起图书查询（关键词为空，查询第一页，一页最多100条）
        reader_request = ApiClient.request("GET", "/api/v1/readers",{ page: 1, page_size: 1 }, null, true)
        // ↑ 发起读者查询，通过项目公共网络模块 ApiClient 直接发送请求，后端返回JSON
        // GET是HTTP请求方法，读一条读者记录，后端分页元数据包含total
        // 第二项是接口
        // readerRequest 存的是请求id
        loan_request = ApiClient.request("GET", "/api/v1/stats", {}, null, true)
    }

    function book_load_fail(message) { // 查询失败，messgae是错误信息
        book_loading = false
        book_rows = []
        kind_rows = []
        book_message = message
        kind_message = "统计未完成：" + message
    }

    function got_books_page(books, meta) { // 接收当前页的图书数据与分页元数据
        if (!book_loading) return
        if (book_page === 1) {
            book_total = meta.total
            book_count = String(book_total)
        }
        let rows = book_rows.slice() // slice() 创建已有图书数组的副本
        for (let i = 0; i < books.length; i++) rows.push(books[i])
        book_rows = rows
        if (book_page < meta.total_pages) {
            book_message = "已读取 " + rows.length + " / " + book_total + " 条"
            book_page++
            Qt.callLater(function() {
                if (page.book_loading)
                    book_search.search("", page.book_page, 100)
            })
            return
        }

        let groups = []
        for (let i = 0; i < rows.length; i++) {
            let row = rows[i]
            let category = row.category
            if (!category) {
                add_count(groups, "empty", "未分类")
            } else {
                add_count(groups, "category:" + category, category)
            }
        }
        groups.sort(function(a,b) { return b.value - a.value })
        kind_rows = groups
        book_loading = false
        book_message = "当前查询范围内的书目总数"
        kind_message = book_total === 0 ? "暂无图书" : "已读取全部 " + book_total + " 条书目"
    }

    function got_stats(result) { // 借阅总数和热门书目
        if (result.body) {
            let data = result.body.data
        } else {
            let data = result.body   // 即 undefined / null
        }
        if (!result.ok || result.status !== 200 || !data
                || !data.popular_books) {
            loan_message = loan_chart_message = result.ok ? "统计响应格式错误" : error_text(result)
            loan_chart_rows = []
            return
        }
        loan_count = String(data.total)
        loan_message = "借阅记录总数"
        const chart_rows = []
        for (let i = 0; i < data.popular_books.length; i++) {
            const book = data.popular_books[i]
            chart_rows.push({ key: String(book.id), label: book.title, value: book.count })
        }
        loan_chart_rows = chart_rows
        loan_chart_message = data.total === 0 ? "暂无借阅记录" : "服务端累计借阅排名（前 " + loan_chart_rows.length + " 项）"
    }

    BookService { // 自己监听自己（connections监听别的对象）
        id: book_search
        // 信号的接收与处理
        // C++网络部分收到数据后 emit booksReceived(books, meta)通知
        onBooksReceived: function(books, meta) { page.got_books_page(books, meta) } // 收到通知后处理
        onStateChanged: { // 监听服务状态变化
            if (page.book_loading && book_search.error !== "")
                page.book_load_fail(book_search.error)
        }
    }

    Connections { // 监听网络模块里ApiClinet的requestFinished 信号,发请求后
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.reader_request !== "" && id === page.reader_request) {
                page.reader_request = ""
                if (result.body) {
                    let meta = result.body.meta
                } else {
                    let meta = result.body //
                }
                if (result.ok && result.status === 200 && meta) {
                    page.reader_count = String(meta.total)
                    page.reader_message = "读者记录总数"
                } else page.reader_message = page.error_text(result)
                return
            }
            if (page.loan_request !== "" && id === page.loan_request) {
                page.loan_request = ""
                page.got_stats(result)
            }
        }
    }
    // result 是 ApiClient 请求完成后，回调的对象，包含这次请求的结果（ok：请求成功，status：HTTP状态码，massage：错误信息，body：JSON内容：meta和data

    Component.onCompleted: reload_data() // 页面创建完就加载数据

    // 画
    ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        contentHeight: content.implicitHeight + 24
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            id: content
            width: Math.max(0, scroll.availableWidth - 8)
            spacing: 18
            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    spacing: 4
                    Label { text: "管理员首页"; font.pixelSize: 26; font.bold: true; color: "#303133" }
                    Label { text: "馆藏与借阅业务概览"; color: "#909399" }
                }
                Item { Layout.fillWidth: true }
                AdminButton { text: "刷新"; enabled: !page.loading; onClicked: page.reload_data() }
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width < 650 ? 1 : 3
                columnSpacing: 18
                rowSpacing: 12
                Repeater {
                    model: [
                        { title: "图书书目", count: page.book_count, message: page.book_message, section: "books", buttonText: "图书管理" },
                        { title: "读者账号", count: page.reader_count, message: page.reader_message, section: "readers", buttonText: "读者管理" },
                        { title: "借阅记录", count: page.loan_count, message: page.loan_message, section: "loans", buttonText: "借阅管理" }
                    ]
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 172
                        radius: 12
                        color: "white"
                        border.color: "#ebeef5"
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 8
                            Label { text: card.modelData.title; color: "#606266"; font.pixelSize: 16 }
                            Label { text: card.modelData.count; color: "#409eff"; font.pixelSize: 34; font.bold: true }
                            Label { Layout.fillWidth: true; text: card.modelData.message; color: "#909399"; wrapMode: Text.Wrap }
                            Item { Layout.fillHeight: true }
                            AdminButton { text: card.modelData.buttonText; onClicked: page.go_section(card.modelData.section) }
                        }
                    }
                }
            }
            Label { text: "数据统计"; font.pixelSize: 20; font.bold: true; color: "#303133" }
            GridLayout {
                Layout.fillWidth: true
                columns: width < 850 ? 1 : 2
                columnSpacing: 18
                rowSpacing: 18
                AdminChart {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 360
                    chart_title: "图书分类统计"
                    description: page.kind_message
                    pie: true
                    series: page.kind_rows
                }
                AdminChart {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 360
                    chart_title: "图书借阅统计"
                    description: page.loan_chart_message
                    pie: false
                    series: page.loan_chart_rows
                }
            }
        }
    }
}
