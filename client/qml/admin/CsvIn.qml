pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import LibraCore.Network 1.0
import client

// 先检查整个文件，管理员确认后再逐条新增书目。
Page {
    id: page
    signal go_back()
    property var rows: []
    property var look_row: null
    property string message: ""
    property string request_id: ""
    property int next_row: 0
    property int imported_count: 0
    property bool running: false
    property bool attempted: false
    readonly property bool saving: running
    readonly property bool can_import: !running && !attempted && rows.length > 0
    readonly property var field_names: ({title:"书名",author:"作者",isbn:"ISBN",publisher:"出版社",category:"分类",published_on:"出版日期",description:"简介"})
    readonly property var fields: ["title", "author", "isbn", "publisher", "category", "published_on", "description"]

    AdminCsvReader { id: reader }
    AdminCsvWriter { id: writer }

    // 引号里的逗号和换行属于当前这列，不能用它们拆开数据。
    function split_csv(text) {
        let records = []
        let record = []
        let field = ""
        let quoted = false
        let closed = false
        for (let i = 0; i < text.length; i++) {
            let character = text[i]
            if (quoted) {
                if (character === '"') {
                    if (text[i + 1] === '"') { field += '"'; i++ }
                    else { quoted = false; closed = true }
                } else field += character
            } else if (character === ',' || character === '\r' || character === '\n') {
                record.push(field)
                field = ""
                closed = false
                if (character !== ',') {
                    records.push(record)
                    record = []
                    if (character === '\r' && text[i + 1] === '\n') i++
                }
            } else if (closed) {
                throw new Error("结束引号后只能是逗号或换行（记录 " + (records.length + 1) + "）")
            } else if (character === '"') {
                if (field !== "") throw new Error("引号位置错误（记录 " + (records.length + 1) + "）")
                quoted = true
            } else field += character
        }
        if (quoted) throw new Error("CSV 引号没有闭合")
        if (record.length > 0 || field !== "" || closed) {
            record.push(field)
            records.push(record)
        }
        return records
    }

    // 把表头换成新增请求用的字段名，再检查每行内容。
    function check_csv(records) {
        if (records.length === 0) throw new Error("文件为空")
        let header = records[0].map(function(s) {
            let name = s.trim()
            for (let key of fields) if (field_names[key] === name) return key
            return name
        })
        let columns = new Set()
        for (let name of header) {
            if (fields.indexOf(name) === -1 || columns.has(name))
                throw new Error("表头有误：" + name)
            columns.add(name)
        }
        if (!columns.has("title") || !columns.has("author") || !columns.has("isbn"))
            throw new Error("必须包含书名、作者和 ISBN 三列")
        let limits = { title: 255, author: 255, isbn: 20, publisher: 255, category: 100, published_on: 10, description: 2000 }
        let result = []
        let isbns = new Set()
        for (let i = 1; i < records.length; i++) {
            let values = records[i]
            if (values.every(function(s) { return s.trim() === "" })) continue
            let row_number = result.length + 1
            let prefix = "第" + row_number + "行："
            if (values.length !== header.length) throw new Error(prefix + "列数与表头不一致")
            let body = {}
            for (let j = 0; j < header.length; j++) {
                let key = header[j]
                let value = values[j].trim()
                if (key === "isbn" && /^[+-]?\d+(\.\d+)?e[+-]?\d+$/i.test(value))
                    throw new Error(prefix + "ISBN 变成了科学计数法，请设为文本后重新填写")
                if (key === "published_on" && value !== "") {
                    let date = value.match(/^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$/)
                    if (!date) throw new Error(prefix + "出版日期格式不对")
                    value = date[1] + "-" + date[2].padStart(2, "0") + "-" + date[3].padStart(2, "0")
                }
                if (value.length > limits[key]) throw new Error(prefix + field_names[key] + " 超过长度限制")
                if (value !== "" || key === "title" || key === "author") body[key] = value
            }
            if (!body.title || !body.author) throw new Error(prefix + "书名和作者不能为空")
            if (!body.isbn) throw new Error(prefix + "ISBN 不能为空")
            if (!/^[0-9]{10}([0-9]{3})?$/.test(body.isbn))
                throw new Error(prefix + "ISBN 必须是 10 位或 13 位数字")
            if (body.published_on) {
                const date = new Date(body.published_on + "T00:00:00Z")
                if (isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== body.published_on || body.published_on.startsWith("0000"))
                    throw new Error(prefix + "出版日期无效")
            }
            if (isbns.has(body.isbn)) throw new Error(prefix + "文件内 ISBN 重复")
            isbns.add(body.isbn)
            result.push({ number: row_number, body: body, state: "待导入" })
            if (result.length > 200) throw new Error("单次最多导入 200 条，请分批处理")
        }
        if (result.length === 0) throw new Error("没有可导入的书目")
        return result
    }

    function read_file(url) {
        if (running) return
        rows = []
        attempted = false
        imported_count = 0
        next_row = 0
        let result = reader.read(url)
        if (result.error !== "") { message = result.error; return }
        try {
            rows = check_csv(split_csv(result.text))
            message = "共 " + rows.length + " 种图书"
        } catch (error) {
            message = String(error.message || error)
        }
    }

    function set_state(index, state) {
        let updated = rows.slice()
        updated[index] = { number: rows[index].number, body: rows[index].body, state: state }
        rows = updated
    }

    function send_next() {
        if (!running || request_id !== "") return
        if (next_row >= rows.length) {
            running = false
            message = "导入完成：已导入 " + imported_count + " 种图书"
            return
        }
        set_state(next_row, "正在导入")
        message = "正在导入：已导入 " + imported_count + " 种图书"
        request_id = ApiClient.request("POST", "/api/v1/books", {}, rows[next_row].body, true)
    }

    function start_import() {
        if (!can_import) return
        attempted = true
        running = true
        next_row = 0
        imported_count = 0
        send_next()
    }

    function book_added(result) {
        let book = result.body ? result.body.data : null
        if (!result.ok || result.status !== 201 || !book) return false
        return !!book.id
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.request_id === "" || id !== page.request_id) return
            page.request_id = ""
            if (page.book_added(result)) {
                page.set_state(page.next_row, "导入成功")
                page.imported_count++
                page.next_row++
                page.send_next()
                return
            }
            // 回复出错时书目可能已经写入，先停下来让管理员核对。
            let uncertain = result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || (result.status >= 200 && result.status < 300)
            let detail = "导入失败"
            if (result.code === "DUPLICATE_RESOURCE") detail = "ISBN已存在"
            else if (result.status === 401) detail = "请重新登录"
            else if (result.status === 403) detail = "没有导入权限"
            else if (result.errorKind === "network") detail = "网络连接异常"
            else if (uncertain) detail = "结果未确认，请核对书目"
            page.set_state(page.next_row, detail)
            page.running = false
            page.message = "导入失败：已导入" + page.imported_count + "种图书，第" + page.rows[page.next_row].number + "行" + detail
            if (result.errorKind === "network")
                page.message += "。网络恢复后，请先核对该书是否已导入。"
        }
    }

    FileDialog {
        id: open_box
        title: "选择图书导入文件"
        fileMode: FileDialog.OpenFile
        nameFilters: ["CSV 文件 (*.csv)"]
        onAccepted: page.read_file(selectedFile)
    }
    FileDialog {
        id: make_box
        title: "保存导入模板"
        fileMode: FileDialog.SaveFile
        nameFilters: ["CSV 文件 (*.csv)"]
        defaultSuffix: "csv"
        onAccepted: {
            let error = writer.save(selectedFile, page.fields.map(k => page.field_names[k]).join(",") + "\r\n")
            page.message = error === "" ? "模板已保存" : error
        }
    }
    AdminDialog {
        id: look_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(600, parent.width - 30)
        height: Math.min(430, parent.height - 30)
        title: "图书资料预览"
        modal: true
        standardButtons: Dialog.Close
        contentItem: Basic.ScrollView {
            clip: true
            TextArea {
                readOnly: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                text: page.look_row ? page.fields.map(function(key) {
                    return page.field_names[key] + "：" + (page.look_row.body[key] || "未填写")
                }).join("\n\n") : ""
            }
        }
    }
    AdminDialog {
        id: sure_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(520, parent.width - 30)
        title: "确认批量导入"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label {
            wrapMode: Text.Wrap
            text: "确定导入这 " + page.rows.length + " 种图书吗？"
        }
        onAccepted: page.start_import()
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12
        AdminButton { text: "← 返回图书管理"; enabled: !page.running; onClicked: page.go_back() }
        Label { text: "批量导入图书"; font.family: "SimSun"; font.pixelSize: 27; font.bold: true }
        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "书名、作者、ISBN 必填，每次最多导入 200 种图书。"; color: "#536b60" }
        RowLayout {
            Layout.fillWidth: true
            AdminButton { text: "下载模板"; enabled: !page.running; onClicked: make_box.open() }
            AdminButton { text: "选择文件"; enabled: !page.running; onClicked: open_box.open() }
            AdminButton { text: "开始导入"; enabled: page.can_import; onClicked: sure_box.open() }
        }
        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: page.message; visible: text !== ""; textFormat: Text.PlainText; color: "#203f36" }
        Flickable {
            id: book_table
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: Math.max(width, 1048)
            contentHeight: height
            ScrollBar.horizontal: Basic.ScrollBar { policy: ScrollBar.AsNeeded }

            // 简介只在预览里显示。
            readonly property var columns: page.fields.slice(0, 6)
            readonly property var widths: [160 + contentWidth - 1048, 110, 150, 125, 95, 110]

            RowLayout {
                x: 10
                height: 32
                spacing: 12
                Repeater {
                    model: book_table.columns
                    TableText {
                        required property int index
                        required property string modelData
                        column_width: book_table.widths[index]
                        text: page.field_names[modelData]
                        font.bold: true
                    }
                }
                TableText { column_width: 100; text: "状态"; font.bold: true; horizontalAlignment: Text.AlignHCenter }
                TableText { column_width: 80; text: "操作"; font.bold: true; horizontalAlignment: Text.AlignHCenter }
            }
            ListView {
                y: 36
                width: book_table.contentWidth
                height: Math.max(0, book_table.height - y - 16)
                clip: true
                spacing: 4
                model: page.rows
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: ListView.view.width
                    height: 64
                    radius: 8
                    color: "#eef3eb"
                    border.color: "#dce6da"
                    RowLayout {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Repeater {
                            model: book_table.columns
                            TableText {
                                required property int index
                                required property string modelData
                                column_width: book_table.widths[index]
                                text: row.modelData.body[modelData] || "暂无"
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                font.bold: index === 0
                                color: "#203f36"
                            }
                        }
                        TableText {
                            column_width: 100
                            text: row.modelData.state
                            horizontalAlignment: Text.AlignHCenter
                            color: row.modelData.state === "导入成功" ? "#305e4d" : "#536b60"
                        }
                        AdminButton {
                            Layout.preferredWidth: 80
                            text: "预览"
                            enabled: !page.running
                            onClicked: {
                                page.look_row = row.modelData
                                look_box.open()
                            }
                        }
                    }
                }
                ScrollBar.vertical: Basic.ScrollBar {}
            }
        }
    }
}
