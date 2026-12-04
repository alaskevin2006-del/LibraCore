pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import LibraCore.Network 1.0
import client

// 管理首页：只统计真实分页数据；不能确认完整性时不显示图表或导出。
Page {
    id: page
    signal sectionRequested(string section)
    readonly property bool saving: false
    property string bookCount: "—"
    property string readerCount: "—"
    property string loanCount: "—"
    property string bookMessage: ""
    property string readerMessage: ""
    property string loanMessage: ""
    property string categoryMessage: ""
    property string loanChartMessage: ""
    property string exportMessage: ""
    property string readerRequest: ""
    property string loanRequest: ""
    property bool scanningBooks: false
    property bool bookComplete: false
    property int bookPage: 1
    property int loanPage: 1
    property int bookTotal: -1
    property int loanTotal: -1
    property int bookPageSize: 0
    property int loanPageSize: 0
    property var bookRows: []
    property var loanRows: []
    property var categoryData: []
    property var loanData: []
    readonly property bool loading: scanningBooks || readerRequest !== "" || loanRequest !== ""
    background: Rectangle { color: "transparent" }

    function errorText(result) {
        if (result.status === 401) return "需要管理员登录"
        if (result.status === 403) return "没有查询权限"
        if (result.status === 404 || result.status === 405)
            return "接口待联调（HTTP " + result.status + "）"
        return result.message || "未取得有效数据"
    }

    // 检查分页字段，避免只统计第一页或把错误响应当成零条记录。
    function validMeta(meta, expectedPage) {
        if (!meta) return false
        return Number.isSafeInteger(meta.total) && meta.total >= 0
               && Number.isInteger(meta.page) && meta.page === expectedPage
               && Number.isInteger(meta.page_size) && meta.page_size >= 1 && meta.page_size <= 100
               && Number.isInteger(meta.total_pages)
               && (meta.total === 0 ? (meta.total_pages === 0 || meta.total_pages === 1)
                   : meta.total_pages === Math.ceil(meta.total / meta.page_size))
    }

    function validPage(rows, meta, expectedPage) {
        if (!validMeta(meta, expectedPage) || !rows || typeof rows === "string"
                || !Number.isInteger(rows.length)) return false
        let remaining = Math.max(0, meta.total - (expectedPage - 1) * meta.page_size)
        return rows.length === Math.min(meta.page_size, remaining)
    }

    function validId(value) {
        if (typeof value === "string" && /^[1-9][0-9]*$/.test(value)) return value
        if (typeof value === "number" && Number.isSafeInteger(value) && value > 0) return String(value)
        return ""
    }

    // 对服务器实际返回的记录分组；数组比对象键更直观。
    function addCount(groups, key, label) {
        for (let i = 0; i < groups.length; i++) {
            if (groups[i].key === key) {
                groups[i].value++
                return
            }
        }
        groups.push({ key: key, label: label, value: 1 })
    }

    function refreshData() {
        if (loading) return
        bookCount = readerCount = loanCount = "—"
        bookMessage = readerMessage = loanMessage = "正在查询"
        categoryMessage = loanChartMessage = "正在读取分页数据…"
        exportMessage = ""
        bookComplete = false
        bookRows = []
        loanRows = []
        categoryData = []
        loanData = []
        bookPage = loanPage = 1
        bookTotal = loanTotal = -1
        bookPageSize = loanPageSize = 0
        scanningBooks = true
        booksApi.search("", 1, 100)
        readerRequest = ApiClient.request("GET", "/api/v1/readers",
                                          { page: 1, page_size: 1 }, null, true)
        requestLoans()
    }

    function failBooks(message) {
        scanningBooks = false
        bookComplete = false
        bookRows = []
        categoryData = []
        bookMessage = message
        categoryMessage = "统计未完成：" + message
    }

    // 图书分页使用 dhw 的 BookService，避免另写网络模块。
    BookService {
        id: booksApi
        onBooksReceived: function(books, meta) { page.acceptBooks(books, meta) }
        onStateChanged: {
            if (page.scanningBooks && booksApi.error !== "")
                page.failBooks(booksApi.error)
        }
    }

    // 下一页放到独立事件中，避免在 BookService 的回调内部重入。
    Timer {
        id: nextBookPage
        interval: 1
        onTriggered: {
            if (page.scanningBooks) booksApi.search("", page.bookPage, 100)
        }
    }

    function acceptBooks(books, meta) {
        if (!scanningBooks) return
        if (!validPage(books, meta, bookPage)) {
            failBooks("图书分页字段或条数不一致")
            return
        }
        if (bookPage === 1) {
            bookTotal = meta.total
            bookPageSize = meta.page_size
            bookCount = String(bookTotal)
        }
        // 小组项目的客户端保护上限，不把过大的部分数据称为完整统计。
        if (meta.total !== bookTotal || meta.page_size !== bookPageSize || bookTotal > 10000) {
            failBooks("分页数据发生变化或超过 10000 条，请使用后端统计接口")
            return
        }
        let rows = bookRows.slice()
        for (let i = 0; i < books.length; i++) rows.push(books[i])
        bookRows = rows
        if (bookPage < meta.total_pages) {
            bookMessage = "已读取 " + rows.length + " / " + bookTotal + " 条"
            bookPage++
            nextBookPage.start()
            return
        }
        if (rows.length !== bookTotal) {
            failBooks("没有读到全部书目")
            return
        }
        let groups = []
        let seen = new Set()
        let missingId = false
        for (let row of rows) {
            let id = validId(row.id)
            if (id === "") missingId = true
            else if (seen.has(id)) {
                failBooks("分页出现重复书目 ID，请刷新重试")
                return
            } else seen.add(id)
            // 分类未返回与明确未分类不是同一件事。
            let category = row.category
            if (category === undefined || (category !== null && typeof category !== "string"))
                addCount(groups, "missing", "分类字段缺失")
            else if (category === null || category.trim() === "")
                addCount(groups, "empty", "未分类")
            else addCount(groups, "category:" + category, category)
        }
        groups.sort(function(a,b) { return b.value - a.value })
        categoryData = groups
        bookComplete = true
        scanningBooks = false
        bookMessage = "当前查询范围内的书目总数"
        categoryMessage = bookTotal === 0 ? "暂无图书" : "已读取全部 " + bookTotal + " 条书目"
        if (missingId && bookTotal > 0) categoryMessage += "；部分 ID 缺失，无法核验唯一性"
    }

    // 借阅按书目统计：只使用真实响应中的 book_id，不以书名或 copy_id 猜测。
    function requestLoans() {
        loanRequest = ApiClient.request("GET", "/api/v1/loans",
                                        { page: loanPage, page_size: 100 }, null, true)
    }

    function acceptLoans(result) {
        if (!result.ok || result.status !== 200) {
            loanMessage = errorText(result)
            loanChartMessage = loanMessage
            loanRows = []
            return
        }
        let body = result.body
        if (!body || !validPage(body.data, body.meta, loanPage)) {
            loanMessage = loanChartMessage = "借阅分页响应不一致，待联调"
            return
        }
        let meta = body.meta
        if (loanPage === 1) {
            loanTotal = meta.total
            loanPageSize = meta.page_size
            loanCount = String(loanTotal)
            loanMessage = "借阅记录总数"
        }
        if (meta.total !== loanTotal || meta.page_size !== loanPageSize || loanTotal > 10000) {
            loanChartMessage = "分页发生变化或超过 10000 条，需后端统计接口"
            loanRows = []
            return
        }
        let rows = loanRows.slice()
        for (let i = 0; i < body.data.length; i++) {
            let row = body.data[i]
            if (!row || validId(row.book_id) === "") {
                loanChartMessage = "借阅响应缺少 book_id，累计借阅次数待联调"
                loanRows = []
                return
            }
            if (validId(row.id) === "") {
                loanChartMessage = "借阅响应缺少有效记录 ID，待联调"
                loanRows = []
                return
            }
            rows.push(row)
        }
        loanRows = rows
        if (loanPage < meta.total_pages) {
            loanChartMessage = "已读取 " + rows.length + " / " + loanTotal + " 条"
            loanPage++
            requestLoans()
            return
        }
        if (rows.length !== loanTotal) {
            loanChartMessage = "借阅记录不完整，待联调"
            return
        }
        let groups = []
        let seen = new Set()
        for (let row of rows) {
            let id = validId(row.id)
            if (seen.has(id)) {
                loanChartMessage = "分页出现重复借阅记录，请刷新"
                return
            }
            seen.add(id)
            let bookId = validId(row.book_id)
            let title = typeof row.title === "string" && row.title !== "" ? row.title : "书目 " + bookId
            addCount(groups, bookId, title)
        }
        groups.sort(function(a,b) { return b.value - a.value })
        loanData = groups.slice(0, 8)
        loanChartMessage = loanTotal === 0 ? "暂无借阅记录" : "按书目统计累计借阅次数（前 " + loanData.length + " 项）"
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.readerRequest !== "" && id === page.readerRequest) {
                page.readerRequest = ""
                if (result.ok && result.status === 200 && result.body
                        && page.validMeta(result.body.meta, 1)) {
                    page.readerCount = String(result.body.meta.total)
                    page.readerMessage = "读者记录总数"
                } else page.readerMessage = page.errorText(result)
                return
            }
            if (page.loanRequest !== "" && id === page.loanRequest) {
                page.loanRequest = ""
                page.acceptLoans(result)
            }
        }
    }

    // CSV 每个字段都加引号，并转义双引号；避免表格软件把文字识别为公式。
    function csvCell(value) {
        let text = value === undefined || value === null ? "" : String(value)
        if (/^[\s\uFEFF]*[=+@-]|^[\t\r\n]/.test(text)) text = "'" + text
        return '"' + text.replace(/"/g, '""') + '"'
    }

    function exportBooks(url) {
        if (!bookComplete || scanningBooks) return
        let fields = ["id", "title", "author", "isbn", "publisher", "category",
                      "published_on", "description", "status", "total_copies", "available_copies"]
        let lines = [fields.join(",")]
        for (let row of bookRows) {
            let cells = []
            for (let field of fields) cells.push(csvCell(row[field]))
            lines.push(cells.join(","))
        }
        let error = csvWriter.save(url, lines.join("\r\n") + "\r\n")
        exportMessage = error === "" ? "已导出 " + bookRows.length + " 条真实书目记录" : "导出失败：" + error
    }
    AdminCsvWriter { id: csvWriter }
    FileDialog {
        id: saveDialog
        title: "保存图书 CSV 文件"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV 文件 (*.csv)"]
        defaultSuffix: "csv"
        onAccepted: page.exportBooks(selectedFile)
    }
    Component.onCompleted: refreshData()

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
                AdminButton { text: "刷新数据"; enabled: !page.loading; onClicked: page.refreshData() }
                AdminButton { primaryAction: true; text: "导出书目 CSV"; enabled: page.bookComplete && !page.scanningBooks; onClicked: saveDialog.open() }
            }
            Label {
                Layout.fillWidth: true
                visible: page.exportMessage !== ""
                text: page.exportMessage
                wrapMode: Text.Wrap
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width < 650 ? 1 : 3
                columnSpacing: 18
                rowSpacing: 12
                Repeater {
                    model: [
                        { title: "图书书目", count: page.bookCount, message: page.bookMessage, section: "books", buttonText: "图书管理" },
                        { title: "读者账号", count: page.readerCount, message: page.readerMessage, section: "readers", buttonText: "读者管理" },
                        { title: "借阅记录", count: page.loanCount, message: page.loanMessage, section: "loans", buttonText: "借阅管理" }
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
                            AdminButton { text: card.modelData.buttonText; onClicked: page.sectionRequested(card.modelData.section) }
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
                    chartTitle: "图书分类统计"
                    description: page.categoryMessage
                    pie: true
                    series: page.categoryData
                }
                AdminChart {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 360
                    chartTitle: "图书借阅统计"
                    description: page.loanChartMessage
                    pie: false
                    series: page.loanData
                }
            }
            Label {
                Layout.fillWidth: true
                text: "统计与 CSV 依据本次图书列表的全部分页（非事务快照）。缺失字段导出为空；归档书目等未返回数据不在范围内。"
                color: "#909399"
                wrapMode: Text.Wrap
            }
        }
    }
}
