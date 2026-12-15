import QtQuick
import QtQuick.Dialogs
import LibraCore.Network 1.0
import client

// 导出全馆图书清单，复用 BookService；不是仅导出当前页。
Item {
    id: exporter
    visible: false
    property bool busy: false
    property int currentPage: 1
    property int total: -1
    property int pageSize: 0
    property var rows: []
    property var ids: new Set()
    property url destination
    signal finished(string message, bool success)
    function open() { if (!busy) saveDialog.open() }
    function fail(message) { busy = false; rows = []; finished("导出失败：" + message, false) }
    function csvCell(value) {
        let text = value === undefined || value === null ? "" : String(value)
        // 避免表格软件把文字识别成公式。
        if (/^[\s\uFEFF]*[=+@-]|^[\t\r\n]/.test(text)) text = "'" + text
        return '"' + text.replace(/"/g, '""') + '"'
    }
    function acceptBooks(books, m) {
        if (!busy) return
        if (!m || m.page !== currentPage || !Number.isSafeInteger(m.total) || m.total < 0 || m.total > 10000 || !Number.isInteger(m.page_size) || m.page_size < 1 || m.page_size > 100 || !Number.isInteger(m.total_pages) || (m.total === 0 ? m.total_pages !== 0 && m.total_pages !== 1 : m.total_pages !== Math.ceil(m.total / m.page_size)) || books.length !== Math.min(m.page_size, Math.max(0,m.total-(m.page-1)*m.page_size))) { fail("图书分页不完整或超出导出上限"); return }
        if (currentPage === 1) { total = m.total; pageSize = m.page_size }
        if (total !== m.total || pageSize !== m.page_size) { fail("查询期间图书数量变化，请重试"); return }
        for (let row of books) {
            let id = typeof row.id === "string" && /^[1-9][0-9]*$/.test(row.id) ? row.id : Number.isSafeInteger(row.id) && row.id > 0 ? String(row.id) : ""
            if (!id || ids.has(id)) { fail("书目编号缺失或重复，无法确认完整清单"); return }
            ids.add(id); rows.push(row)
        }
        if (currentPage < m.total_pages) { currentPage++; nextPage.start(); return }
        if (rows.length !== total) { fail("未读取全部图书"); return }
        let fields = ["title","author","isbn","publisher","category","published_on","description","status","total_copies","available_copies"]
        let headers = ["书名","作者","ISBN","出版社","分类","出版日期","简介","书目状态","馆藏总量","可借数量"]
        let lines = [headers.map(function(value) { return exporter.csvCell(value) }).join(",")]
        for (let row of rows) lines.push(fields.map(function(key) {
            if (key === "status") return csvCell(row[key] === "active" ? "在架" : row[key] === "archived" ? "已下架" : "未知")
            return csvCell(row[key])
        }).join(","))
        let error = writer.save(destination, lines.join("\r\n") + "\r\n")
        let count = rows.length
        busy = false; rows = []
        finished(error ? "导出失败：" + error : "已导出 " + count + " 种图书", !error)
    }
    BookService {
        id: booksApi
        onBooksReceived: function(books, meta) { exporter.acceptBooks(books, meta) }
        onStateChanged: if (exporter.busy && booksApi.error !== "") exporter.fail(booksApi.error)
    }
    Timer { id: nextPage; interval: 1; onTriggered: if (exporter.busy) booksApi.search("", exporter.currentPage, 100) }
    AdminCsvWriter { id: writer }
    FileDialog {
        id: saveDialog; title: "保存图书清单"; fileMode: FileDialog.SaveFile; nameFilters: ["CSV 表格 (*.csv)"]; defaultSuffix: "csv"
        onAccepted: {
            exporter.destination = selectedFile; exporter.currentPage = 1; exporter.total = -1; exporter.pageSize = 0; exporter.rows = []; exporter.ids = new Set(); exporter.busy = true
            booksApi.search("", 1, 100)
        }
    }
}
