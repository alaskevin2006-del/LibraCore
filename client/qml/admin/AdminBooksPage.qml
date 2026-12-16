pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0
import "AdminValidation.js" as Validation

Page {
    id: page
    property string detailId: ""
    property string writeId: ""
    property string writeMethod: ""
    property string keyword: ""
    property string activeCategory: ""
    readonly property var categoryOptions: {
        const names = categoryCatalog.categories.slice()
        if (activeCategory !== "" && !names.includes(activeCategory))
            names.push(activeCategory)
        return [{ label: "全部分类", value: "" }].concat(
            names.map(name => ({ label: name, value: name })))
    }
    property bool fetchingBooks: false
    property int nextBookPage: 1
    property double expectedBookTotal: 0
    property int expectedBookPageSize: 0
    property var pendingBookRows: []
    property var selectedBook: ({})
    property var bookRows: []
    property int selectedIndex: -1
    property string detailNote: ""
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
    property string archiveError: ""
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
    readonly property bool loading: fetchingBooks || detailId !== ""
    readonly property bool saving: writeId !== "" || copiesDialog.saving || exporter.busy || (importLoader.item && importLoader.item.saving) || false
    readonly property bool busy: loading || saving
    readonly property bool hasSelection: selectedIndex >= 0
    readonly property bool hasBookId: hasSelection && Validation.normalizeId(selectedBook.id) !== ""

    ListModel { id: bookModel }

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

    function loadBooks() {
        if (busy) return
        nextBookPage = 1
        expectedBookTotal = 0
        expectedBookPageSize = 0
        pendingBookRows = []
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
        fetchingBooks = true
        booksApi.search(keyword, 1, 100, activeCategory)
    }

    function searchBooks(input) {
        if (busy) return
        if (input.length > 100) {
            feedbackSuccess = false
            feedback = "搜索关键词最多 100 个字符"
            return
        }
        restoreIndex = -1
        keyword = input
        feedback = ""
        loadBooks()
    }

    BookService {
        id: booksApi
        onBooksReceived: function(books, meta) { page.acceptBookPage(books, meta) }
        onStateChanged: {
            if (page.fetchingBooks && booksApi.error !== "")
                page.failBookQuery(booksApi.error)
        }
    }

    // 当前回复处理完后，再读取下一批书目。
    Timer {
        id: bookPageTimer
        interval: 1
        onTriggered: booksApi.search(page.keyword, page.nextBookPage, 100, page.activeCategory)
    }

    AdminBookCategories { id: categoryCatalog }

    function failBookQuery(message) {
        bookPageTimer.stop()
        pendingBookRows = []
        queryError = message
        fetchingBooks = false
        finishRefresh(false)
    }

    function acceptBookPage(books, meta) {
        if (!fetchingBooks) return
        if (!Validation.validPage(books, meta, nextBookPage)) {
            failBookQuery("图书列表数据不完整，请刷新重试")
            return
        }
        if (nextBookPage === 1) {
            expectedBookTotal = meta.total
            expectedBookPageSize = meta.page_size
        } else if (meta.total !== expectedBookTotal || meta.page_size !== expectedBookPageSize) {
            failBookQuery("读取期间图书列表发生变化，请刷新重试")
            return
        }

        for (const book of books)
            pendingBookRows.push(book)
        if (nextBookPage < meta.total_pages) {
            nextBookPage++
            bookPageTimer.start()
            return
        }
        if (pendingBookRows.length !== expectedBookTotal) {
            failBookQuery("未读取全部书目，请刷新重试")
            return
        }
        showBooks(pendingBookRows)
        pendingBookRows = []
        fetchingBooks = false
        finishRefresh(true)
    }

    function showBooks(books) {
        let incomplete = 0
        let rows = []
        if (books.length > 0) {
            let first = books[0]
            console.log("[图书字段]", Object.keys(first).join(", "),
                        "id 类型:", typeof first.id, "status 类型:", typeof first.status)
        }
        for (let book of books) {
            let id = Validation.normalizeId(book.id)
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
        if (restoreIndex >= 0) {
            let index = Math.min(restoreIndex, bookModel.count - 1)
            restoreIndex = -1
            Qt.callLater(function() {
                if (index >= 0 && !page.detailVisible)
                    bookList.positionViewAtIndex(index, ListView.Beginning)
            })
        }
        console.log("[图书列表] 查询成功，共", bookModel.count, "条，字段不完整", incomplete, "条")
        if (incomplete > 0) {
            console.warn("[图书列表] 部分记录缺少有效字符串 ID、库存或状态；不猜测缺失字段")
            let warning = "部分书目资料不完整；缺少有效 ID 时只能查看。"
            listWarning = warning
        }
    }

    // 先用列表已有的资料打开详情，再请求更多字段。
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

    function backToList() {
        if (busy) return
        detailVisible = false
        detailNote = ""
        if (listDirty) {
            listDirty = false
            loadBooks()
        } else {
            restoreIndex = -1
        }
    }

    function refreshAfterWrite() {
        // 写入后先更新详情，回到列表时再重新查询。
        listDirty = true
        detailStale = true
        loadDetail()
    }

    function sendWrite(method, path, body) {
        if (busy) return
        archiveError = ""
        feedback = ""
        writeMethod = method
        writeId = ApiClient.request(method, path, {}, body, true)
    }

    function handleDetailResponse(result) {
        detailId = ""
        if (!result.ok || result.status !== 200) {
            console.warn("[图书详情] HTTP", result.status, result.code, result.errorKind)
            detailNote = "独立详情未取得：" + errorText(result)
                              + (detailStale ? "。上次资料可能已过期，请刷新核对。" : "。当前仅展示此前已取得的资料。")
            finishRefresh(false)
            return
        }
        let book = result.body ? result.body.data : null
        if (!book || Validation.normalizeId(book.id) !== selectedBook.id ||
            typeof book.title !== "string" || typeof book.author !== "string") {
            detailNote = "详情资料不完整，当前展示此前取得的资料。"
            finishRefresh(false)
            return
        }
        let merged = Object.assign({}, selectedBook, book)
        merged.id = Validation.normalizeId(book.id)
        if (detailStale) {
            // 更新后未返回的状态和库存显示为未知，避免沿用旧值。
            for (let key of ["status", "total_copies", "available_copies"])
                if (book[key] === undefined) merged[key] = undefined
        }
        selectedBook = merged
        detailRecord = book
        detailReady = true
        detailStale = false
        detailNote = book.status === undefined || book.total_copies === undefined
                          || book.available_copies === undefined
                          ? "部分状态或库存资料缺失。" : ""
        finishRefresh(true)
    }

    function handleWriteResponse(result) {
        writeId = ""
        let expected = 200
        if (writeMethod === "POST") expected = 201
        if (writeMethod === "DELETE") expected = 204
        if (!result.ok || result.status !== expected) {
            console.warn("[书目写操作]", writeMethod, "HTTP", result.status, result.code, result.errorKind)
            let message = errorText(result)
            if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500) {
                message += "；写入结果未确认，请关闭弹窗并刷新核对后再试。"
                if (detailVisible) {
                    listDirty = true
                    detailStale = true
                    detailNote = "上次写入结果未确认，请刷新详情。"
                }
            }
            if (writeMethod === "DELETE")
                archiveError = message
            else
                editor.errorMessage = message
            return
        }
        editor.close()
        archiveDialog.close()
        categoryCatalog.reload()
        if (writeMethod === "DELETE") {
            pendingSuccess = "图书已下架"
            listDirty = false
            restoreIndex = -1
            loadBooks()
        } else if (writeMethod === "PATCH") {
            pendingSuccess = "图书资料修改成功"
            refreshAfterWrite()
        } else {
            pendingSuccess = "新增图书成功，可在详情中添加馆藏"
            loadBooks()
        }
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.detailId !== "" && id === page.detailId)
                page.handleDetailResponse(result)
            else if (page.writeId !== "" && id === page.writeId)
                page.handleWriteResponse(result)
        }
    }

    Component.onCompleted: {
        loadBooks()
        categoryCatalog.reload()
    }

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
            AdminSearchBar {
                id: bookSearch
                Layout.fillWidth: true
                spacing: 5
                fillControlsHeight: false
                placeholderText: "搜索书名、作者或 ISBN"
                onSearchRequested: function(keyword) { page.searchBooks(keyword) }

                ComboBox {
                    model: page.categoryOptions
                    textRole: "label"
                    valueRole: "value"
                    currentValue: page.activeCategory
                    Layout.preferredWidth: 160
                    onActivated: function(index) {
                        page.activeCategory = valueAt(index)
                        bookSearch.submitSearch()
                    }
                }
            }
            AdminButton {
                text: "重置"
                onClicked: {
                    bookSearch.keyword = ""
                    page.activeCategory = ""
                    bookSearch.submitSearch()
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            enabled: !page.busy
            AdminButton { primaryAction: true; text: "＋ 新增图书"; onClicked: editor.openForBook(null) }
            AdminButton { text: "批量导入"; onClicked: page.importVisible = true }
            AdminButton { text: "导出图书清单"; onClicked: exporter.open() }
            AdminButton {
                text: "刷新"
                onClicked: {
                    page.loadBooks()
                    categoryCatalog.reload()
                }
            }
        }
        Label {
            Layout.fillWidth: true
            text: "点击任意书目查看详情及管理操作"
            elide: Text.ElideRight
        }
        AdminNotice { Layout.fillWidth: true; message: page.feedback; success: page.feedbackSuccess; onDismissed: page.feedback = "" }
        Label {
            Layout.fillWidth: true
            visible: categoryCatalog.error !== ""
            text: "分类加载失败，可点击“刷新”重试。"
            color: "#909399"
            wrapMode: Text.Wrap
        }
        Label { Layout.fillWidth: true; text: page.listWarning; visible: text !== ""; wrapMode: Text.Wrap; color: "#909399" }
        Label { text: "正在导出图书清单…"; visible: exporter.busy }
        BusyIndicator { running: page.busy; visible: running; Layout.alignment: Qt.AlignHCenter }
        Label { Layout.fillWidth: true; text: page.queryError; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
        AdminButton { text: "重试查询"; visible: page.queryError !== ""; enabled: !page.busy; onClicked: page.loadBooks() }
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
        Label {
            Layout.fillWidth: true
            text: page.loading || page.queryError !== "" ? "未取得总数" : "共 " + bookModel.count + " 种书目"
        }
    }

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
                editor.openForBook(page.detailRecord)
        }
        onCopiesRequested: {
            if (page.canManageCopies && !page.busy)
                copiesDialog.openForBook(page.selectedBook.id, page.selectedBook.title)
        }
        onArchiveRequested: {
            if (page.canManageCopies && !page.hasBorrowedCopies && !page.busy) {
                page.archiveError = ""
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
                    if (refresh) {
                        page.loadBooks()
                        categoryCatalog.reload()
                    }
                }
            }
        }
    }

    AdminBookEditor {
        id: editor
        parent: Overlay.overlay
        anchors.centerIn: parent
        saving: page.saving
        canEdit: page.canEdit
        categories: categoryCatalog.categories
        onSubmitted: function(body) {
            if (editor.editing)
                page.sendWrite("PATCH", "/api/v1/books/" + page.selectedBook.id, body)
            else
                page.sendWrite("POST", "/api/v1/books", body)
        }
    }

    // 下架会保留历史借阅记录。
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
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#b3261e"; text: page.archiveError; visible: text !== "" }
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
