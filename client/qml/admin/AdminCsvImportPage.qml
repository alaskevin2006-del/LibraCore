pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import LibraCore.Network 1.0
import client

// CSV 导入：先完整校验，再依次调用已约定的书目新增接口。
Page {
    id: page
    property var rows: []
    property var previewRow: null
    property string message: "请选择 UTF-8 CSV 文件"
    property string requestId: ""
    property int nextIndex: 0
    property int confirmedCount: 0
    property bool running: false
    property bool attempted: false
    property bool stopRequested: false
    readonly property bool saving: running
    readonly property bool canImport: !running && !attempted && rows.length > 0
    readonly property var fields: ["title", "author", "isbn", "publisher", "category", "published_on", "description"]

    AdminCsvReader { id: reader }
    AdminCsvWriter { id: writer }

    // 支持逗号、双引号转义、引号内换行、CRLF 和 LF。
    // 解析失败立即停止，避免错误地拆分字段。
    function parseCsv(text) {
        let records = []
        let record = []
        let field = ""
        let quoted = false
        let closed = false
        for (let i = 0; i < text.length; i++) {
            let c = text[i]
            if (quoted) {
                if (c === '"') {
                    if (text[i + 1] === '"') { field += '"'; i++ }
                    else { quoted = false; closed = true }
                } else field += c
            } else if (c === ',' || c === '\r' || c === '\n') {
                record.push(field)
                field = ""
                closed = false
                if (c !== ',') {
                    records.push(record)
                    record = []
                    if (c === '\r' && text[i + 1] === '\n') i++
                }
            } else if (closed) {
                throw new Error("结束引号后只能是逗号或换行（记录 " + (records.length + 1) + "）")
            } else if (c === '"') {
                if (field !== "") throw new Error("引号位置错误（记录 " + (records.length + 1) + "）")
                quoted = true
            } else field += c
        }
        if (quoted) throw new Error("CSV 引号没有闭合")
        if (record.length > 0 || field !== "" || closed) {
            record.push(field)
            records.push(record)
        }
        return records
    }

    // 按 OpenAPI BookCreate 检查字段。只允许新增书目，不导入 ID 或库存。
    function validateCsv(records) {
        if (records.length === 0) throw new Error("文件为空")
        let header = records[0].map(function(s) { return s.trim() })
        let columns = new Set()
        for (let name of header) {
            if (fields.indexOf(name) === -1 || columns.has(name))
                throw new Error("表头不支持或重复：" + name + "；请使用导入模板")
            columns.add(name)
        }
        if (!columns.has("title") || !columns.has("author"))
            throw new Error("必须包含 title 和 author 两列")
        let limits = { title: 255, author: 255, isbn: 20, publisher: 255, category: 100, published_on: 10, description: 2000 }
        let result = []
        let isbns = new Set()
        for (let i = 1; i < records.length; i++) {
            let values = records[i]
            if (values.every(function(s) { return s.trim() === "" })) continue
            let prefix = "第 " + (i + 1) + " 条 CSV 记录："
            if (values.length !== header.length) throw new Error(prefix + "列数与表头不一致")
            let body = {}
            for (let j = 0; j < header.length; j++) {
                let key = header[j]
                let value = values[j].trim()
                if (value.length > limits[key]) throw new Error(prefix + key + " 超过长度限制")
                if (value !== "" || key === "title" || key === "author") body[key] = value
            }
            if (!body.title || !body.author) throw new Error(prefix + "书名和作者不能为空")
            if (body.published_on) {
                let date = body.published_on
                let parsed = new Date(date + "T00:00:00Z")
                if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || date.startsWith("0000") || isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== date)
                    throw new Error(prefix + "出版日期必须是有效的 YYYY-MM-DD")
            }
            if (body.isbn) {
                if (isbns.has(body.isbn)) throw new Error(prefix + "文件内 ISBN 重复")
                isbns.add(body.isbn)
            }
            result.push({ number: i + 1, body: body, state: "待提交" })
            if (result.length > 200) throw new Error("单次最多导入 200 条，请分批处理")
        }
        if (result.length === 0) throw new Error("没有可导入的书目")
        return result
    }

    function loadFile(url) {
        if (running) return
        rows = []
        attempted = false
        confirmedCount = 0
        nextIndex = 0
        let result = reader.read(url)
        if (result.error !== "") { message = result.error; return }
        try {
            rows = validateCsv(parseCsv(result.text))
            message = "校验通过，共 " + rows.length + " 条；尚未向服务器提交"
        } catch (error) { message = String(error.message || error) }
    }

    function setRowState(index, state) {
        let updated = rows.slice()
        updated[index] = { number: rows[index].number, body: rows[index].body, state: state }
        rows = updated
    }

    function startImport() {
        if (!canImport) return
        attempted = true
        running = true
        stopRequested = false
        nextIndex = 0
        confirmedCount = 0
        submitNext()
    }

    function submitNext() {
        if (!running || requestId !== "") return
        if (nextIndex >= rows.length || stopRequested) {
            running = false
            message = "已确认新增 " + confirmedCount + " / " + rows.length + " 条；" + (nextIndex >= rows.length ? "本批结束" : "已停止，剩余记录未提交")
            return
        }
        setRowState(nextIndex, "正在提交")
        message = "正在提交第 " + (nextIndex + 1) + " / " + rows.length + " 条"
        requestId = ApiClient.request("POST", "/api/v1/books", {}, rows[nextIndex].body, true)
    }

    function validCreated(result) {
        let book = result.body ? result.body.data : null
        if (!result.ok || result.status !== 201 || !book) return false
        let id = book.id
        let valid = (typeof id === "string" && /^[1-9][0-9]*$/.test(id)) || (typeof id === "number" && Number.isSafeInteger(id) && id > 0)
        return valid && book.title === rows[nextIndex].body.title && book.author === rows[nextIndex].body.author
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.requestId === "" || id !== page.requestId) return
            page.requestId = ""
            if (page.validCreated(result)) {
                page.setRowState(page.nextIndex, "新增成功")
                page.confirmedCount++
                page.nextIndex++
                page.submitNext()
                return
            }
            // 网络/JSON/5xx/异常成功响应可能已经写入，绝不自动重试。
            let uncertain = result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || (result.status >= 200 && result.status < 300)
            let detail = result.status === 401 ? "需要管理员登录" : result.status === 403 ? "没有管理员权限" : (result.status === 404 || result.status === 405) ? "新增接口待联调" : (result.message || "响应未确认")
            page.setRowState(page.nextIndex, uncertain ? "结果未确认" : "提交失败")
            page.running = false
            page.message = "已确认新增 " + page.confirmedCount + " 条；第 " + page.rows[page.nextIndex].number + " 条记录停止：" + detail + "。请先核对数据库，勿重复导入整批文件。"
        }
    }

    FileDialog {
        id: openDialog
        title: "选择书目导入文件"
        fileMode: FileDialog.OpenFile
        nameFilters: ["CSV 文件 (*.csv)"]
        onAccepted: page.loadFile(selectedFile)
    }
    FileDialog {
        id: templateDialog
        title: "保存空白导入模板"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV 文件 (*.csv)"]
        defaultSuffix: "csv"
        onAccepted: {
            let error = writer.save(selectedFile, page.fields.join(",") + "\r\n")
            page.message = error === "" ? "空白模板已保存" : error
        }
    }
    // 点击预览行可以核对全部字段，而不只是书名和 ISBN。
    AdminDialog {
        id: previewDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(600, parent.width - 30)
        height: Math.min(430, parent.height - 30)
        title: "书目字段预览"
        modal: true
        standardButtons: Dialog.Close
        contentItem: ScrollView {
            clip: true
            TextArea {
                readOnly: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                text: page.previewRow ? page.fields.map(function(key) {
                    return key + "：" + (page.previewRow.body[key] || "未填写")
                }).join("\n\n") : ""
            }
        }
    }
    AdminDialog {
        id: confirmDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(520, parent.width - 30)
        title: "确认新增书目"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label {
            wrapMode: Text.Wrap
            text: "将依次新增 " + page.rows.length + " 条书目。不会创建馆藏副本，不覆盖已有记录；每条独立提交，失败不会回滚此前成功记录。确认继续？"
        }
        onAccepted: page.startImport()
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12
        Label { text: "CSV 图书导入"; font.pixelSize: 24; font.bold: true }
        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "仅新增书目。UTF-8 CSV，单批最多 200 条；先校验预览，再提交。点击记录可查看全部字段。已有 ISBN 由服务器校验。导出文件包含只读字段，不能直接作为导入模板。"; color: "#606266" }
        RowLayout {
            Layout.fillWidth: true
            AdminButton { text: "下载空白模板"; enabled: !page.running; onClicked: templateDialog.open() }
            AdminButton { text: "选择 CSV"; enabled: !page.running; onClicked: openDialog.open() }
            AdminButton { text: "确认导入"; primaryAction: true; enabled: page.canImport; onClicked: confirmDialog.open() }
            AdminButton { text: "停止后续提交"; enabled: page.running && !page.stopRequested; onClicked: page.stopRequested = true }
        }
        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: page.message; color: "#303133" }
        ProgressBar { Layout.fillWidth: true; visible: page.attempted; from: 0; to: Math.max(1, page.rows.length); value: page.confirmedCount }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 5
            model: page.rows
            delegate: Rectangle {
                id: row
                required property var modelData
                width: ListView.view.width
                height: 65
                radius: 6
                color: "#f5f7fa"
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    Label { text: "#" + row.modelData.number; color: "#909399" }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: row.modelData.body.title; elide: Text.ElideRight; font.bold: true }
                        Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: row.modelData.body.author + "  ·  ISBN: " + (row.modelData.body.isbn || "未填写"); elide: Text.ElideRight }
                    }
                    Label { text: row.modelData.state; color: row.modelData.state === "新增成功" ? "#238636" : "#606266" }
                    AdminButton {
                        text: "预览"
                        enabled: !page.running
                        onClicked: {
                            page.previewRow = row.modelData
                            previewDialog.open()
                        }
                    }
                }
            }
            ScrollBar.vertical: ScrollBar {}
        }
    }
}
