import QtQuick
import QtQuick.Dialogs
import LibraCore.Network 1.0
import "AdminValidation.js" as Validation
import client

// 从第一页收集书目，全部查完后再保存 CSV。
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
        // 给可能被当成公式的内容加文字前缀。
        if (/^[\s\uFEFF]*[=+@-]|^[\t\r\n]/.test(text)) text = "'" + text
        return '"' + text.replace(/"/g, '""') + '"'
    }
    function acceptBooks(books, m) {
        if (!busy) return
        if (!Validation.validPage(books, m, currentPage) || m.total > 10000) {
            fail("图书分页不完整或超出导出上限")
            return
        }
        if (currentPage === 1) { total = m.total; pageSize = m.page_size }
        if (total !== m.total || pageSize !== m.page_size) { fail("查询期间图书数量变化，请重试"); return }
        for (let row of books) {
            const id = Validation.normalizeId(row.id)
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
