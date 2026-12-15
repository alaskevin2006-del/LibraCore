pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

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
    // 列表保持在原处，详情在同一管理模块中切换
    property bool detailVisible: false
    property bool detailReady: false
    property bool listDirty: false
    property bool detailStale: false
    property var detailRecord: ({})
    property int restoreIndex: -1
    readonly property bool canManageCopies: hasBookId && !detailStale
                                            && selectedBook.status === "active"
    readonly property bool canEdit: hasBookId && detailReady && !detailStale
                                    && selectedBook.status !== "archived"
    property string queryError: ""
    property string formError: ""
    property string feedback: ""
    property bool feedbackSuccess: false
    property string pendingSuccess: ""
    property string listWarning: ""
    property bool importVisible: false
    readonly property bool hasBorrowedCopies: Number.isInteger(selectedBook.total_copies) && Number.isInteger(selectedBook.available_copies) && selectedBook.total_copies > selectedBook.available_copies
    function finishRefresh(ok) {
        if (pendingSuccess !== "") {
            feedbackSuccess = ok
            feedback = pendingSuccess + (ok ? "" : "；资料更新失败，请刷新核对")
            pendingSuccess = ""
        }
    }
    readonly property bool loading: booksApi.loading || detailId !== ""
    readonly property bool saving: writeId !== "" || copiesDialog.saving || exporter.busy || (importLoader.item && importLoader.item.saving) || false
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
        if (result.code === "RESOURCE_IN_USE") return "该书仍有借出副本，不能下架"
        if (result.code === "DUPLICATE_RESOURCE") return "数据重复，请检查 ISBN 等字段"
        if (result.body && result.body.detail) return String(result.body.detail)
        return result.message || "请求失败，请核对服务器状态"
    }

    // 恢复原来已使用的 BookService 查询；分类筛选待公共模块支持后再接入
    function loadBooks(pageNumber) {
        if (saving || detailId !== "") return
        requestedPage = pageNumber
        detailVisible = false
        detailReady = false
        detailStale = false
        detailRecord = ({})
        selectedBook = ({})
        selectedIndex = -1
        bookRows = []
        queryError = ""
        listWarning = ""
        bookModel.clear()
        booksApi.search(keyword, pageNumber, 20, categoryFilter.text)
    }

    function searchBooks() {
        if (busy) return
        let input = searchInput.text.trim()
        if (input.length > 100) {
            feedbackSuccess = false
            feedback = "搜索关键词最多 100 个字符"
            return
        }
        restoreIndex = -1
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
                page.finishRefresh(false)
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
                        cover_url: book.cover_url,
                        published_year: book.published_year,
                        publish_year: book.publish_year,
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
        if (restoreIndex >= 0) {
            let index = Math.min(restoreIndex, bookModel.count - 1)
            restoreIndex = -1
            Qt.callLater(function() {
                if (index >= 0 && !page.detailVisible)
                    bookList.positionViewAtIndex(index, ListView.Beginning)
            })
        }
        console.log("[图书列表] 查询成功，当前页", bookModel.count, "条，字段不完整", incomplete, "条")
        if (incomplete > 0) {
            console.warn("[图书列表] 部分记录缺少有效字符串 ID、库存或状态；不猜测缺失字段")
            let warning = "部分书目资料不完整；缺少有效 ID 时只能查看。"
            listWarning = warning
        }
        finishRefresh(true)
    }

    // 点击列表即打开详情。先展示列表真实数据，再请求完整详情。
    function openDetail(index) {
        if (busy || index < 0 || index >= bookRows.length) return
        selectedIndex = index
        restoreIndex = bookList.indexAt(4, bookList.contentY + 4)
        if (restoreIndex < 0) restoreIndex = index
        selectedBook = bookRows[index]
        detailRecord = ({})
        detailReady = false
        detailStale = false
        detailVisible = true
        detailView.resetScroll()
        feedback = ""
        loadDetail()
    }

    function loadDetail() {
        if (busy || !detailVisible) return
        detailReady = false
        detailRecord = ({})
        if (!hasBookId) {
            detailNote = "列表未提供有效书目 ID；仅展示已获得的资料，管理操作待联调。"
            return
        }
        detailNote = "正在获取完整图书详情…"
        detailId = ApiClient.request("GET", "/api/v1/books/" + selectedBook.id, {}, null, true)
    }

    // 返回时保持查询条件及页码；只有成功写入后才重新查询。
    function backToList() {
        if (busy) return
        detailVisible = false
        detailNote = ""
        if (listDirty) {
            listDirty = false
            loadBooks(currentPage)
        } else {
            restoreIndex = -1
        }
    }

    function refreshAfterWrite() {
        // 写操作可能改变库存或排序，返回时重新读取列表。
        listDirty = true
        detailStale = true
        loadDetail()
    }

    function openEditor(book, edit, readOnlyMode) {
        originalBook = book
        editing = edit
        editor.viewOnly = readOnlyMode
        formError = ""
        titleInput.text = book.title ?? ""
        authorInput.text = book.author ?? ""
        isbnInput.text = book.isbn ?? ""
        publisherInput.text = book.publisher ?? ""
        bookCategoryInput.text = book.category ?? ""
        let rawDate = String(book.published_on ?? "")
        dateInput.text = /^\d{4}-\d{2}-\d{2}$/.test(rawDate) ? rawDate : ""
        dateInput.initialText = dateInput.text
        descriptionInput.text = book.description ?? ""
        editor.open()
    }

    // 空的非必填字段使用 null；日期要求 YYYY-MM-DD
    function optionalText(text) {
        let value = text.trim()
        return value === "" ? null : value
    }

    function submitBook() {
        if (saving || editor.viewOnly || (editing && !canEdit)) return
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
            if (!canEdit) return
            // PATCH 只提交实际修改的字段，避免清空接口未返回的资料
            let changes = {}
            for (let key of Object.keys(body)) {
                // 旧接口只有出版年份时，未填写新日期不代表清空原日期。
                if (key === "published_on" && dateInput.text === dateInput.initialText) continue
                let before = originalBook[key] ?? null
                if (typeof before === "string") before = optionalText(before)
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
                    page.detailNote = "独立详情未取得：" + page.errorText(result)
                                      + (page.detailStale ? "。上次资料可能已过期，请刷新核对。" : "。当前仅展示此前已取得的资料。")
                    page.finishRefresh(false)
                    return
                }
                let book = result.body ? result.body.data : null
                if (!book || page.normalizeId(book.id) !== page.selectedBook.id ||
                    typeof book.title !== "string" || typeof book.author !== "string") {
                    page.detailNote = "详情资料不完整，当前展示此前取得的资料。"
                    page.finishRefresh(false)
                    return
                }
                // 保留实际返回的资料；不把缺失状态、库存猜成正常值。
                let merged = Object.assign({}, page.selectedBook, book)
                merged.id = page.normalizeId(book.id)
                if (page.detailStale) {
                    // 写入后缺少的新字段不能继续作为最新数据展示。
                    for (let key of ["status", "total_copies", "available_copies"])
                        if (book[key] === undefined) merged[key] = undefined
                }
                page.selectedBook = merged
                page.detailRecord = book
                page.detailReady = true
                page.detailStale = false
                page.detailNote = book.status === undefined || book.total_copies === undefined
                                  || book.available_copies === undefined
                                  ? "部分状态或库存资料缺失。" : ""
                page.finishRefresh(true)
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
                if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500) {
                    page.formError += "；写入结果未确认，请关闭弹窗并刷新核对后再试。"
                    if (page.detailVisible) {
                        page.listDirty = true
                        page.detailStale = true
                        page.detailNote = "上次写入结果未确认，请刷新详情。"
                    }
                }
                return
            }
            editor.close()
            archiveDialog.close()
            if (page.writeMethod === "DELETE") {
                page.pendingSuccess = "图书已下架"
                page.listDirty = false
                page.restoreIndex = -1
                page.loadBooks(1)
            } else if (page.writeMethod === "PATCH") {
                page.pendingSuccess = "图书资料修改成功"
                page.refreshAfterWrite()
            } else {
                page.pendingSuccess = "新增图书成功，可在详情中添加馆藏"
                page.loadBooks(1)
            }
        }
    }

    Component.onCompleted: loadBooks(1)

    // 图书列表及操作栏
    ColumnLayout {
        id: listContent
        visible: !page.detailVisible && !page.importVisible
        anchors.fill: parent
        anchors.margins: 20
        spacing: 8

        Label { text: "图书管理"; font.pixelSize: 24; font.bold: true }
        RowLayout {
            Layout.fillWidth: true
            enabled: !page.busy
            AdminField {
                id: searchInput
                Layout.fillWidth: true
<<<<<<< HEAD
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
=======
                placeholderText: "搜索书名、作者或 ISBN"
                maximumLength: 100
                onAccepted: page.searchBooks()
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
            }
            AdminButton { text: "搜索"; primaryAction: true; onClicked: page.searchBooks() }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            enabled: !page.busy
            AdminButton { primaryAction: true; text: "＋ 新增图书"; onClicked: page.openEditor({}, false, false) }
            AdminButton { text: "批量导入"; onClicked: page.importVisible = true }
            AdminButton { text: "导出图书清单"; onClicked: exporter.open() }
            AdminButton { text: "刷新"; onClicked: page.loadBooks(page.currentPage) }
        }
        Label {
            Layout.fillWidth: true
            text: "点击任意书目查看详情及管理操作"
            elide: Text.ElideRight
        }
        AdminNotice { Layout.fillWidth: true; message: page.feedback; success: page.feedbackSuccess; onDismissed: page.feedback = "" }
        Label { Layout.fillWidth: true; text: page.listWarning; visible: text !== ""; wrapMode: Text.Wrap; color: "#909399" }
        Label { text: "正在导出图书清单…"; visible: exporter.busy }
        BusyIndicator { running: page.busy; visible: running; Layout.alignment: Qt.AlignHCenter }
        Label { Layout.fillWidth: true; text: page.queryError; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
        AdminButton { text: "重试查询"; visible: page.queryError !== ""; enabled: !page.busy; onClicked: page.loadBooks(page.requestedPage) }
        Label { text: "暂无匹配的图书"; visible: !page.loading && page.queryError === "" && bookModel.count === 0 }

        ListView {
            id: bookList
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
                    anchors.rightMargin: 38
                    Label {
                        Layout.fillWidth: true
                        font.bold: true
                        color: "#303133"
                        textFormat: Text.PlainText
                        text: rowItem.bookTitle + " · " + rowItem.author
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        color: "#303133"
                        textFormat: Text.PlainText
                        text: "ISBN：" + (rowItem.isbn || "无") + "   分类：" + (rowItem.category || "未分类")
                              + "   馆藏：" + rowItem.totalCopies + "   可借：" + rowItem.availableCopies
                              + (rowItem.bookStatus === "archived" ? "   已下架" : rowItem.bookStatus === "unknown" ? "   状态未知" : "")
                        elide: Text.ElideRight
                    }
                }
                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "›"
                    color: "#909399"
                    font.pixelSize: 24
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: !page.busy
                    onClicked: page.openDetail(rowItem.index)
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

    // 详情仅负责展示和发出操作信号；网络及弹窗仍由本页管理。
    AdminBookDetailPage {
        id: detailView
        anchors.fill: parent
        visible: page.detailVisible && !page.importVisible
        book: page.selectedBook
        note: page.detailNote
        feedback: page.feedback
        feedbackSuccess: page.feedbackSuccess
        onFeedbackDismissed: page.feedback = ""
        busy: page.busy
        hasBookId: page.hasBookId
        canEdit: page.canEdit
        canManage: page.canManageCopies
        canArchive: page.canManageCopies && !page.hasBorrowedCopies
        onBackRequested: page.backToList()
        onRefreshRequested: page.loadDetail()
        onEditRequested: {
            if (page.canEdit && !page.busy)
                page.openEditor(page.detailRecord, true, false)
        }
        onCopiesRequested: {
            if (page.canManageCopies && !page.busy)
                copiesDialog.openForBook(page.selectedBook.id, page.selectedBook.title)
        }
        onArchiveRequested: {
            if (page.canManageCopies && !page.hasBorrowedCopies && !page.busy) {
                page.formError = ""
                archiveDialog.open()
            }
        }
    }

    AdminBookExport {
        id: exporter
        onFinished: function(message, ok) { page.feedbackSuccess = ok; page.feedback = message }
    }
    Loader {
        id: importLoader
        anchors.fill: parent
        active: page.importVisible
        visible: active
        sourceComponent: Component {
            AdminCsvImportPage {
                id: importPage
                onBackRequested: {
                    if (importPage.saving) return
                    let refresh = importPage.attempted
                    page.importVisible = false
                    if (refresh) page.loadBooks(page.currentPage)
                }
            }
        }
    }

    // 新增和编辑共用表单；提交成功后才关闭
    AdminDialog {
        id: editor
        property bool viewOnly: false
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(620, parent.width - 30)
        height: Math.min(540, parent.height - 30)
        modal: true
        closePolicy: Popup.NoAutoClose
        title: viewOnly ? "图书详情" : (page.editing ? "编辑图书资料" : "新增图书")

        contentItem: ScrollView {
            id: formScroll
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                width: formScroll.availableWidth
                spacing: 8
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
                    AdminField { id: dateInput; property string initialText: ""; Layout.fillWidth: true; maximumLength: 10; placeholderText: "YYYY-MM-DD，可留空"; readOnly: editor.viewOnly || page.saving }
                    Label { text: "简介"; Layout.alignment: Qt.AlignTop }
                    TextArea {
                        id: descriptionInput
                        textFormat: TextEdit.PlainText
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
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: editor.viewOnly ? "关闭" : "取消"; enabled: !page.saving; onClicked: editor.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { primaryAction: true; text: page.saving ? "保存中…" : "保存"; visible: !editor.viewOnly; enabled: !page.saving && (!page.editing || page.canEdit); onClicked: page.submitBook(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    // DELETE 实际是下架，不物理删除历史
    AdminDialog {
        id: archiveDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(450, parent.width - 30)
        modal: true
        closePolicy: Popup.NoAutoClose
        title: "确认下架图书"
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: "确定下架《" + (page.selectedBook.title ?? "") + "》吗？\n\n下架后：\n· 读者不能搜索或借阅该书。\n· 现有可借馆藏不再提供借阅服务。\n· 历史借阅记录仍然保留。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#c45656"; text: "暂不支持重新上架，请谨慎操作。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#b3261e"; text: page.formError; visible: text !== "" }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: archiveDialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: "确认下架"; dangerAction: true; enabled: !page.busy && page.canManageCopies && !page.hasBorrowedCopies; onClicked: page.sendWrite("DELETE", "/api/v1/books/" + page.selectedBook.id, null); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    BookCopiesDialog {
        id: copiesDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        onClosed: {
            if (copiesDialog.changed) {
                page.feedback = ""
                page.pendingSuccess = ""
                page.refreshAfterWrite()
            }
        }
    }
}
