pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0
import "../components"

Page {
    id: page

    // 查询、选择和提交状态
    property string detailId: ""
    property string writeId: ""
    property string writeMethod: ""
    property string keyword: ""
    property int currentPage: 1
    property int requestedPage: 1
    property int totalPages: 0
    property int totalBooks: 0
    property var selectedBook: ({})
    property var bookRows: []
    property int selectedIndex: -1
    property var originalBook: ({})
    property string detailNote: ""
    property bool editing: false
    property bool detailEditing: false
    property string queryError: ""
    property string formError: ""
    property string feedback: ""
    readonly property bool loading: booksApi.loading || detailId !== ""
    readonly property bool saving: writeId !== "" || copiesDialog.saving
    readonly property bool busy: loading || saving
    readonly property bool hasSelection: selectedIndex >= 0
    readonly property bool hasBookId: hasSelection && validId(selectedBook.id)

    ListModel { id: bookModel }

    // 接口中的 ID 是字符串，避免 BIGINT 转为 JS 数值后丢失精度
    function validId(value) {
        return typeof value === "string" && /^[1-9][0-9]*$/.test(value)
    }

    // 数字 ID 仅在 JS 可精确表示时转换；不猜测其他字段是主键
    function normalizeId(value) {
        if (validId(value)) return value
        if (typeof value === "number" && Number.isSafeInteger(value) && value > 0)
            return String(value)
        return ""
    }

    function errorText(result) {
        if (result.status === 404 || result.status === 405)
            return "接口或资源待联调（HTTP " + result.status + "）"
        if (result.status === 401) return "请使用真实管理员账号登录后重试"
        if (result.status === 403) return "当前账号没有操作权限"
        if (result.code === "RESOURCE_IN_USE") return "该书仍有借出副本，不能归档"
        if (result.code === "DUPLICATE_RESOURCE") return "数据重复，请检查 ISBN 等字段"
        if (result.body && result.body.detail) return String(result.body.detail)
        return result.message || "请求失败，请核对服务器状态"
    }

    // 恢复原来已使用的 BookService 查询；分类筛选待公共模块支持后再接入
    function loadBooks(pageNumber) {
        if (saving || detailId !== "") return
        requestedPage = pageNumber
        selectedBook = ({})
        selectedIndex = -1
        bookRows = []
        queryError = ""
        bookModel.clear()
        booksApi.search(keyword, pageNumber, 20, categoryFilter.text)
    }

    function searchBooks() {
        if (busy) return
        let input = searchBar.keyword.trim()
        if (input.length > 100) {
            feedback = "搜索关键词最多 100 个字符"
            return
        }
        keyword = input
        feedback = ""
        loadBooks(1)
    }

    // C++ 已检查 data、meta 和基本图书字段，QML 直接遍历 Qt 列表
    BookService {
        id: booksApi
        onBooksReceived: function(books, meta) {
            page.showBooks(books, meta)
        }
        onStateChanged: {
            if (booksApi.error !== "") {
                page.queryError = booksApi.error
                console.warn("[图书列表]", booksApi.error)
            }
        }
    }

    function showBooks(books, meta) {
        bookModel.clear()
        let incomplete = 0
        let rows = []
        if (books.length > 0) {
            let first = books[0]
            console.log("[图书字段]", Object.keys(first).join(", "),
                        "id 类型:", typeof first.id, "status 类型:", typeof first.status)
        }
        for (let book of books) {
            let id = normalizeId(book.id)
            // 保留列表实际提供的资料，供只读查看；缺少的字段不编造
            rows.push({ id: id, title: book.title, author: book.author,
                        isbn: book.isbn, publisher: book.publisher,
                        category: book.category, published_on: book.published_on,
                        description: book.description, status: book.status,
                        total_copies: book.total_copies, available_copies: book.available_copies })
            let status = book.status === "active" || book.status === "archived" ? book.status : "unknown"
            let total = Number.isInteger(book.total_copies) && book.total_copies >= 0
                        ? String(book.total_copies) : "未知"
            let available = Number.isInteger(book.available_copies) && book.available_copies >= 0
                            ? String(book.available_copies) : "未知"
            if (id === "" || status === "unknown" || total === "未知" || available === "未知")
                incomplete++
            bookModel.append({
                bookId: id,
                bookTitle: book.title,
                author: book.author,
                isbn: String(book.isbn ?? ""),
                category: String(book.category ?? ""),
                totalCopies: total,
                availableCopies: available,
                bookStatus: status
            })
        }
        bookRows = rows
        currentPage = meta.page
        totalPages = meta.total_pages
        totalBooks = meta.total
        queryError = ""
        console.log("[图书列表] 查询成功，当前页", bookModel.count, "条，字段不完整", incomplete, "条")
        if (incomplete > 0) {
            console.warn("[图书列表] 部分记录缺少有效字符串 ID、库存或状态；不猜测缺失字段")
            feedback = "部分图书字段不完整，缺失信息显示为未知；无有效 ID 的记录不可操作。"
        }
    }

    // 查看详情、编辑都先读取所选书目的完整信息
    function loadDetail(edit) {
        if (busy || !hasSelection) return
        detailEditing = edit
        feedback = ""
        if (!hasBookId) {
            if (!edit) showListDetail("服务器列表未提供有效书目 ID。以下仅为列表资料，未返回字段留空。")
            else feedback = "缺少有效书目 ID，编辑待联调"
            return
        }
        detailId = ApiClient.request("GET", "/api/v1/books/" + selectedBook.id, {}, null, true)
    }

    // 详情接口未就绪时，仅显示已经真实获取的列表信息
    function showListDetail(message) {
        openEditor(selectedBook, false, true)
        detailNote = message
    }

    function selectBook(index) {
        if (index < 0 || index >= bookRows.length) return
        selectedIndex = index
        selectedBook = bookRows[index]
        feedback = ""
    }

    function openEditor(book, edit, readOnlyMode) {
        originalBook = book
        detailNote = ""
        editing = edit
        editor.viewOnly = readOnlyMode
        formError = ""
        titleInput.text = book.title ?? ""
        authorInput.text = book.author ?? ""
        isbnInput.text = book.isbn ?? ""
        publisherInput.text = book.publisher ?? ""
        bookCategoryInput.text = book.category ?? ""
        dateInput.text = book.published_on ?? ""
        descriptionInput.text = book.description ?? ""
        editor.open()
    }

    // 空的非必填字段使用 null；日期要求 YYYY-MM-DD
    function optionalText(text) {
        let value = text.trim()
        return value === "" ? null : value
    }

    function submitBook() {
        if (saving || editor.viewOnly) return
        let title = titleInput.text.trim()
        let author = authorInput.text.trim()
        let date = dateInput.text.trim()
        formError = ""
        if (title === "" || author === "") {
            formError = "请填写书名和作者"
            return
        }
        if (date !== "") {
            if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || date.startsWith("0000")) {
                formError = "出版日期格式应为 YYYY-MM-DD"
                return
            }
            let parsed = new Date(date + "T00:00:00Z")
            if (isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== date) {
                formError = "请输入真实有效的出版日期"
                return
            }
        }
        if (descriptionInput.text.length > 2000) {
            formError = "简介最多 2000 字符"
            return
        }
        let body = {
            title: title,
            author: author,
            isbn: optionalText(isbnInput.text),
            publisher: optionalText(publisherInput.text),
            category: optionalText(bookCategoryInput.text),
            published_on: optionalText(dateInput.text),
            description: optionalText(descriptionInput.text)
        }
        if (editing) {
            if (!hasBookId) return
            // PATCH 只提交实际修改的字段，避免清空接口未返回的资料
            let changes = {}
            for (let key of Object.keys(body)) {
                let before = originalBook[key] ?? null
                if (before === "") before = null
                if (body[key] !== before) changes[key] = body[key]
            }
            if (Object.keys(changes).length === 0) {
                formError = "没有修改内容"
                return
            }
            sendWrite("PATCH", "/api/v1/books/" + selectedBook.id, changes)
        } else {
            sendWrite("POST", "/api/v1/books", body)
        }
    }

    function sendWrite(method, path, body) {
        if (busy) return
        formError = ""
        feedback = ""
        writeMethod = method
        writeId = ApiClient.request(method, path, {}, body, true)
    }

    // 区分列表、详情和写入响应，不接收其他页面的请求结果
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.detailId !== "" && id === page.detailId) {
                page.detailId = ""
                if (!result.ok || result.status !== 200) {
                    console.warn("[图书详情] HTTP", result.status, result.code, result.errorKind)
                    page.feedback = "图书详情 HTTP " + result.status + "：" + page.errorText(result)
                    if (!page.detailEditing) page.showListDetail(page.feedback + "。以下仅为列表资料。")
                    return
                }
                let book = result.body ? result.body.data : null
                if (result.body) console.log("[详情响应字段]", Object.keys(result.body).join(", "))
                if (book) console.log("[详情数据字段]", Object.keys(book).join(", "), "id 类型:", typeof book.id)
                if (!book || page.normalizeId(book.id) !== page.selectedBook.id ||
                    typeof book.title !== "string" || typeof book.author !== "string") {
                    page.feedback = "书目详情响应格式错误，需核对真实接口字段"
                    if (!page.detailEditing) page.showListDetail(page.feedback + "。以下仅为列表资料。")
                    return
                }
                page.openEditor(book, page.detailEditing, !page.detailEditing)
                return
            }
            if (page.writeId === "" || id !== page.writeId) return
            page.writeId = ""
            let expected = 200
            if (page.writeMethod === "POST") expected = 201
            if (page.writeMethod === "DELETE") expected = 204
            if (!result.ok || result.status !== expected) {
                console.warn("[书目写操作]", page.writeMethod, "HTTP", result.status, result.code, result.errorKind)
                page.formError = page.errorText(result)
                if (result.errorKind === "network" || result.errorKind === "json")
                    page.formError += "；写入结果未确认，请关闭弹窗并刷新核对后再试。"
                return
            }
            editor.close()
            archiveDialog.close()
            page.feedback = "保存成功，正在刷新列表"
            if (page.writeMethod === "DELETE") page.feedback = "书目已归档，正在刷新列表"
            if (page.writeMethod === "POST") page.feedback = "新增成功，可在馆藏管理中增加副本"
            // 新增、归档后回到第一页，避免停留在已不存在的末页
            page.loadBooks(page.writeMethod === "PATCH" ? page.currentPage : 1)
        }
    }

    Component.onCompleted: loadBooks(1)

    // 图书列表及操作栏
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 8

        Label { text: "图书管理"; font.pixelSize: 24; font.bold: true }
        RowLayout {
            Layout.fillWidth: true
            enabled: !page.busy
            // 直接复用 dhw 的搜索组件
            BookSearchBar {
                id: searchBar
                Layout.fillWidth: true
                onSearchRequested: function(keyword) { page.searchBooks() }
            }
            TextField {
                id: categoryFilter
                placeholderText: "分类（精确匹配）"
                maximumLength: 100
                Layout.preferredWidth: 160
                onAccepted: page.searchBooks()
            }
            AdminButton { text: "筛选"; onClicked: page.searchBooks() }
            AdminButton {
                text: "重置"
                onClicked: { searchBar.keyword = ""; categoryFilter.text = ""; page.searchBooks() }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            enabled: !page.busy
            AdminButton { primaryAction: true; text: "新增书目"; onClicked: page.openEditor({}, false, false) }
            AdminButton { text: "查看详情"; enabled: page.hasSelection; onClicked: page.loadDetail(false) }
            AdminButton { text: "编辑书目"; enabled: page.hasBookId; onClicked: page.loadDetail(true) }
            AdminButton {
                text: "馆藏管理"
                enabled: page.hasBookId && page.selectedBook.status === "active"
                onClicked: copiesDialog.openForBook(page.selectedBook.id, page.selectedBook.title)
            }
            AdminButton {
                text: "归档书目"
                enabled: page.hasBookId && page.selectedBook.status === "active"
                onClicked: { page.formError = ""; archiveDialog.open() }
            }
            AdminButton { text: "刷新"; onClicked: page.loadBooks(page.currentPage) }
        }
        Label {
            Layout.fillWidth: true
            text: page.hasSelection ? "已选：" + page.selectedBook.title + (!page.hasBookId ? "（缺少有效 ID，仅可查看）" : page.selectedBook.status !== "active" ? "（未确认在架状态，暂不可归档或管理馆藏）" : "") : "点击列表中的书目进行管理"
            elide: Text.ElideRight
        }
        Label { Layout.fillWidth: true; text: page.feedback; visible: text !== ""; wrapMode: Text.Wrap }
        BusyIndicator { running: page.busy; visible: running; Layout.alignment: Qt.AlignHCenter }
        Label { Layout.fillWidth: true; text: page.queryError; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
        AdminButton { text: "重试查询"; visible: page.queryError !== ""; enabled: !page.busy; onClicked: page.loadBooks(page.requestedPage) }
        Label { text: "暂无匹配的图书"; visible: !page.loading && page.queryError === "" && bookModel.count === 0 }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: bookModel
            visible: page.queryError === "" && !booksApi.loading
            delegate: Rectangle {
                id: rowItem
                required property int index
                required property string bookId
                required property string bookTitle
                required property string author
                required property string isbn
                required property string category
                required property string totalCopies
                required property string availableCopies
                required property string bookStatus
                width: ListView.view.width
                height: 70
                color: page.selectedIndex === index ? "#e8f3ff" : "#f5f7fa"
                border.color: page.selectedIndex === index ? "#409eff" : "#ebeef5"
                radius: 6
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    Label {
                        Layout.fillWidth: true
                        font.bold: true
                        color: "#303133"
                        text: rowItem.bookTitle + " · " + rowItem.author
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        color: "#303133"
                        text: "ISBN：" + (rowItem.isbn || "无") + "   分类：" + (rowItem.category || "未分类")
                              + "   馆藏：" + rowItem.totalCopies + "   可借：" + rowItem.availableCopies
                              + (rowItem.bookStatus === "archived" ? "   已归档" : rowItem.bookStatus === "unknown" ? "   状态未知" : "")
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !page.busy
                    onClicked: page.selectBook(rowItem.index)
                }
            }
            ScrollBar.vertical: ScrollBar {}
        }
        RowLayout {
            Layout.fillWidth: true
            enabled: !page.busy && page.queryError === ""
            AdminButton { text: "上一页"; enabled: page.currentPage > 1; onClicked: page.loadBooks(page.currentPage - 1) }
            Label { text: page.totalPages === 0 ? "0 / 0" : page.currentPage + " / " + page.totalPages }
            AdminButton { text: "下一页"; enabled: page.currentPage < page.totalPages; onClicked: page.loadBooks(page.currentPage + 1) }
            Label { text: page.loading || page.queryError !== "" ? "未取得总数" : "共 " + page.totalBooks + " 种书目"; Layout.fillWidth: true }
        }
    }

    // 查看、新增和编辑共用表单；提交成功后才关闭
    Dialog {
        id: editor
        property bool viewOnly: false
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(620, parent.width - 30)
        height: Math.min(540, parent.height - 30)
        modal: true
        closePolicy: Popup.NoAutoClose
        title: viewOnly ? "书目详情" : (page.editing ? "编辑书目" : "新增书目")

        contentItem: ScrollView {
            id: formScroll
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                width: formScroll.availableWidth
                spacing: 8
                Label {
                    Layout.fillWidth: true
                    visible: page.detailNote !== ""
                    text: page.detailNote
                    wrapMode: Text.Wrap
                }
                GridLayout {
                    columns: 2
                    Layout.fillWidth: true
                    Label { text: "书名 *" }
                    AdminField { id: titleInput; Layout.fillWidth: true; maximumLength: 255; readOnly: editor.viewOnly || page.saving }
                    Label { text: "作者 *" }
                    AdminField { id: authorInput; Layout.fillWidth: true; maximumLength: 255; readOnly: editor.viewOnly || page.saving }
                    Label { text: "ISBN" }
                    AdminField { id: isbnInput; Layout.fillWidth: true; maximumLength: 20; readOnly: editor.viewOnly || page.saving }
                    Label { text: "出版社" }
                    AdminField { id: publisherInput; Layout.fillWidth: true; maximumLength: 255; readOnly: editor.viewOnly || page.saving }
                    Label { text: "分类" }
                    AdminField { id: bookCategoryInput; Layout.fillWidth: true; maximumLength: 100; readOnly: editor.viewOnly || page.saving }
                    Label { text: "出版日期" }
                    AdminField { id: dateInput; Layout.fillWidth: true; maximumLength: 10; placeholderText: "YYYY-MM-DD，可留空"; readOnly: editor.viewOnly || page.saving }
                    Label { text: "简介"; Layout.alignment: Qt.AlignTop }
                    TextArea {
                        id: descriptionInput
                        Layout.fillWidth: true
                        Layout.preferredHeight: 120
                        wrapMode: TextEdit.Wrap
                        readOnly: editor.viewOnly || page.saving
                    }
                }
                Label { Layout.fillWidth: true; text: page.formError; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
            }
        }
        footer: DialogButtonBox {
            AdminButton { text: editor.viewOnly ? "关闭" : "取消"; enabled: !page.saving; onClicked: editor.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { primaryAction: true; text: page.saving ? "保存中…" : "保存"; visible: !editor.viewOnly; enabled: !page.saving; onClicked: page.submitBook(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    // DELETE 实际是归档，不物理删除历史
    Dialog {
        id: archiveDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(450, parent.width - 30)
        modal: true
        closePolicy: Popup.NoAutoClose
        title: "确认归档书目"
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "确认归档《" + (page.selectedBook.title ?? "") + "》？历史记录保留，仍有借出副本时服务器将拒绝。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#b3261e"; text: page.formError; visible: text !== "" }
        }
        footer: DialogButtonBox {
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: archiveDialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: "确认归档"; enabled: !page.saving && page.hasBookId && page.selectedBook.status === "active"; onClicked: page.sendWrite("DELETE", "/api/v1/books/" + page.selectedBook.id, null); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    BookCopiesDialog {
        id: copiesDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        onClosed: {
            if (copiesDialog.changed) {
                page.feedback = "馆藏操作结束，正在重新查询书目数量"
                page.loadBooks(page.currentPage)
            }
        }
    }
}
