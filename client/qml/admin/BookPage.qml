pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page
    property string detail_request: ""
    property string save_request: ""
    property string save_way: ""
    property string keyword: ""
    property string now_kind: ""
    readonly property var kind_choices: {
        const names = kind_list.categories.slice()
        if (now_kind !== "" && !names.includes(now_kind))
            names.push(now_kind)
        return [{ label: "全部分类", value: "" }].concat(
            names.map(name => ({ label: name, value: name })))
    }
    property bool book_loading: false
    property int next_book_page: 1
    property double book_total: 0
    property var got_books: []
    property var now_book: ({})
    property var book_rows: []
    property int now_index: -1
    property string detail_message: ""
    property bool show_detail: false
    property bool detail_ready: false
    property bool need_reload: false
    property bool detail_old: false
    property var book_detail: ({})
    property int old_index: -1
    readonly property bool can_change_copies: has_book_id && !detail_old
                                            && now_book.status === "active"
    readonly property bool can_edit: has_book_id && detail_ready && !detail_old
                                    && now_book.status !== "archived"
    property string load_error: ""
    property string remove_error: ""
    property string feedback: ""
    property bool show_success: false
    property string save_tip: ""
    property string list_tip: ""
    property bool show_import: false
    readonly property bool has_borrowed: Number.isInteger(now_book.total_copies) && Number.isInteger(now_book.available_copies) && now_book.total_copies > now_book.available_copies
    readonly property bool loading: book_loading || detail_request !== ""
    readonly property bool saving: save_request !== "" || copy_box.saving || exporter.busy || (csv_loader.item && csv_loader.item.saving) || false
    readonly property bool busy: loading || saving
    readonly property bool has_book_id: now_index >= 0 && !!now_book.id

    ListModel { id: book_model }

    function error_text(result) {
        if (result.status === 404 || result.status === 405)
            return "接口或资源待联调（HTTP " + result.status + "）"
        if (result.status === 401) return "请使用真实管理员账号登录后重试"
        if (result.status === 403) return "当前账号没有操作权限"
        if (result.code === "RESOURCE_IN_USE") return "该书仍有借出副本，不能下架"
        if (result.code === "DUPLICATE_RESOURCE") return "数据重复，请检查 ISBN 等字段"
        if (result.body && result.body.detail) return String(result.body.detail)
        return result.message || "请求失败，请核对服务器状态"
    }

    function after_reload(ok) {
        if (save_tip !== "") {
            show_success = ok
            feedback = save_tip + (ok ? "" : "；资料更新失败，请刷新核对")
            save_tip = ""
        }
    }
    function load_books() {
        if (busy) return
        next_book_page = 1
        book_total = 0
        got_books = []
        show_detail = false
        detail_ready = false
        detail_old = false
        book_detail = ({})
        now_book = ({})
        now_index = -1
        book_rows = []
        load_error = ""
        list_tip = ""
        book_model.clear()
        book_loading = true
        book_search.search(keyword, 1, 100, now_kind)
    }

    function find_books(input) {
        if (busy) return
        old_index = -1
        keyword = input
        feedback = ""
        load_books()
    }

    function book_load_fail(message) {
        page_timer.stop()
        got_books = []
        load_error = message
        book_loading = false
        after_reload(false)
    }

    function show_books(books) {
        let has_missing = false
        let rows = []
        for (let book of books) {
            const id = String(book.id ?? "")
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
                has_missing = true
            book_model.append({
                book_id: id,
                book_title: book.title,
                author: book.author,
                isbn: String(book.isbn ?? ""),
                category: String(book.category ?? ""),
                total_count: total,
                left_count: available,
                book_status: status
            })
        }
        book_rows = rows
        if (old_index >= 0) {
            let index = Math.min(old_index, book_model.count - 1)
            old_index = -1
            Qt.callLater(function() {
                if (index >= 0 && !page.show_detail)
                    book_list.positionViewAtIndex(index, ListView.Beginning)
            })
        }
        if (has_missing)
            list_tip = "部分书目资料不完整；缺少有效 ID 时只能查看。"
    }

    function got_book_page(books, meta) {
        if (!book_loading) return
        if (meta.page !== next_book_page) {
            book_load_fail("图书列表数据不完整，请刷新重试")
            return
        }
        if (next_book_page === 1) {
            book_total = meta.total
        } else if (meta.total !== book_total) {
            book_load_fail("读取期间图书列表发生变化，请刷新重试")
            return
        }

        for (const book of books)
            got_books.push(book)
        if (next_book_page < meta.total_pages) {
            next_book_page++
            page_timer.start()
            return
        }
        if (got_books.length !== book_total) {
            book_load_fail("未读取全部书目，请刷新重试")
            return
        }
        show_books(got_books)
        got_books = []
        book_loading = false
        after_reload(true)
    }

    function load_detail() {
        if (busy || !show_detail) return
        detail_ready = false
        book_detail = ({})
        if (!has_book_id) {
            detail_message = "列表未提供有效书目 ID；仅展示已获得的资料，管理操作待联调。"
            return
        }
        detail_message = "正在获取完整图书详情…"
        detail_request = ApiClient.request("GET", "/api/v1/books/" + now_book.id, {}, null, true)
    }

    // 先用列表已有的资料打开详情，再请求更多字段。
    function open_detail(index) {
        if (busy || index < 0 || index >= book_rows.length) return
        now_index = index
        old_index = book_list.indexAt(4, book_list.contentY + 4)
        if (old_index < 0) old_index = index
        now_book = book_rows[index]
        book_detail = ({})
        detail_ready = false
        detail_old = false
        show_detail = true
        detail_page.scroll_top()
        feedback = ""
        load_detail()
    }

    function back_list() {
        if (busy) return
        show_detail = false
        detail_message = ""
        if (need_reload) {
            need_reload = false
            load_books()
        } else {
            old_index = -1
        }
    }

    function reload_detail() {
        // 写入后先更新详情，回到列表时再重新查询。
        need_reload = true
        detail_old = true
        load_detail()
    }

    function send_save(method, path, body) {
        if (busy) return
        remove_error = ""
        feedback = ""
        save_way = method
        save_request = ApiClient.request(method, path, {}, body, true)
    }

    function got_detail(result) {
        detail_request = ""
        if (!result.ok || result.status !== 200) {
            console.warn("[图书详情] HTTP", result.status, result.code, result.errorKind)
            detail_message = "独立详情未取得：" + error_text(result)
                              + (detail_old ? "。上次资料可能已过期，请刷新核对。" : "。当前仅展示此前已取得的资料。")
            after_reload(false)
            return
        }
        let book = result.body ? result.body.data : null
        if (!book || String(book.id) !== now_book.id) {
            detail_message = "详情资料不完整，当前展示此前取得的资料。"
            after_reload(false)
            return
        }
        let merged = Object.assign({}, now_book, book)
        merged.id = String(book.id)
        if (detail_old) {
            // 更新后未返回的状态和库存显示为未知，避免沿用旧值。
            for (let key of ["status", "total_copies", "available_copies"])
                if (book[key] === undefined) merged[key] = undefined
        }
        now_book = merged
        book_detail = book
        detail_ready = true
        detail_old = false
        detail_message = book.status === undefined || book.total_copies === undefined
                          || book.available_copies === undefined
                          ? "部分状态或库存资料缺失。" : ""
        after_reload(true)
    }

    function got_save(result) {
        save_request = ""
        let expected = 200
        if (save_way === "POST") expected = 201
        if (save_way === "DELETE") expected = 204
        if (!result.ok || result.status !== expected) {
            console.warn("[书目写操作]", save_way, "HTTP", result.status, result.code, result.errorKind)
            let message = error_text(result)
            if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500) {
                message += "；写入结果未确认，请关闭弹窗并刷新核对后再试。"
                if (show_detail) {
                    need_reload = true
                    detail_old = true
                    detail_message = "上次写入结果未确认，请刷新详情。"
                }
            }
            if (save_way === "DELETE")
                remove_error = message
            else
                editor.error_message = message
            return
        }
        editor.close()
        remove_box.close()
        kind_list.reload()
        if (save_way === "DELETE") {
            save_tip = "图书已下架"
            need_reload = false
            old_index = -1
            load_books()
        } else if (save_way === "PATCH") {
            save_tip = "图书资料修改成功"
            reload_detail()
        } else {
            save_tip = "新增图书成功，可在详情中添加馆藏"
            load_books()
        }
    }

    BookService {
        id: book_search
        onBooksReceived: function(books, meta) { page.got_book_page(books, meta) }
        onStateChanged: {
            if (page.book_loading && book_search.error !== "")
                page.book_load_fail(book_search.error)
        }
    }

    // 当前回复处理完后，再读取下一批书目。
    Timer {
        id: page_timer
        interval: 1
        onTriggered: book_search.search(page.keyword, page.next_book_page, 100, page.now_kind)
    }

    BookKinds { id: kind_list }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.detail_request !== "" && id === page.detail_request)
                page.got_detail(result)
            else if (page.save_request !== "" && id === page.save_request)
                page.got_save(result)
        }
    }

    Component.onCompleted: {
        load_books()
        kind_list.reload()
    }

    ColumnLayout {
        id: list_area
        visible: !page.show_detail && !page.show_import
        anchors.fill: parent
        anchors.margins: 20
        spacing: 8

        Label { text: "图书管理"; font.pixelSize: 24; font.bold: true }
        RowLayout {
            Layout.fillWidth: true
            enabled: !page.busy
            FindBar {
                id: book_find
                Layout.fillWidth: true
                spacing: 5
                fill_height: false
                placeholderText: "搜索书名、作者或 ISBN"
                onSearchRequested: function(keyword) { page.find_books(keyword) }

                ComboBox {
                    model: page.kind_choices
                    textRole: "label"
                    valueRole: "value"
                    currentValue: page.now_kind
                    Layout.preferredWidth: 160
                    onActivated: function(index) {
                        page.now_kind = valueAt(index)
                        book_find.submitSearch()
                    }
                }
            }
            AdminButton {
                text: "重置"
                onClicked: {
                    book_find.keyword = ""
                    page.now_kind = ""
                    book_find.submitSearch()
                }
            }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            enabled: !page.busy
            AdminButton { main_button: true; text: "＋ 新增图书"; onClicked: editor.open_book(null) }
            AdminButton { text: "批量导入"; onClicked: page.show_import = true }
            AdminButton { text: "导出图书清单"; onClicked: exporter.open() }
            AdminButton {
                text: "刷新"
                onClicked: {
                    page.load_books()
                    kind_list.reload()
                }
            }
        }
        Label {
            Layout.fillWidth: true
            text: "点击任意书目查看详情及管理操作"
            elide: Text.ElideRight
        }
        Tips { Layout.fillWidth: true; message: page.feedback; success: page.show_success; onDismissed: page.feedback = "" }
        Label {
            Layout.fillWidth: true
            visible: kind_list.error !== ""
            text: "分类加载失败，可点击“刷新”重试。"
            color: "#909399"
            wrapMode: Text.Wrap
        }
        Label { Layout.fillWidth: true; text: page.list_tip; visible: text !== ""; wrapMode: Text.Wrap; color: "#909399" }
        Label { text: "正在导出图书清单…"; visible: exporter.busy }
        BusyIndicator { running: page.busy; visible: running; Layout.alignment: Qt.AlignHCenter }
        Label { Layout.fillWidth: true; text: page.load_error; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
        AdminButton { text: "重试查询"; visible: page.load_error !== ""; enabled: !page.busy; onClicked: page.load_books() }
        Label { text: "暂无匹配的图书"; visible: !page.loading && page.load_error === "" && book_model.count === 0 }

        ListView {
            id: book_list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: book_model
            visible: page.load_error === "" && !book_search.loading
            delegate: Rectangle {
                id: book_row
                required property int index
                required property string book_id
                required property string book_title
                required property string author
                required property string isbn
                required property string category
                required property string total_count
                required property string left_count
                required property string book_status
                width: ListView.view.width
                height: 70
                color: page.now_index === index ? "#e8f3ff" : "#f5f7fa"
                border.color: page.now_index === index ? "#409eff" : "#ebeef5"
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
                        text: book_row.book_title + " · " + book_row.author
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        color: "#303133"
                        textFormat: Text.PlainText
                        text: "ISBN：" + (book_row.isbn || "无") + "   分类：" + (book_row.category || "未分类")
                              + "   馆藏：" + book_row.total_count + "   可借：" + book_row.left_count
                              + (book_row.book_status === "archived" ? "   已下架" : book_row.book_status === "unknown" ? "   状态未知" : "")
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
                    onClicked: page.open_detail(book_row.index)
                }
            }
            ScrollBar.vertical: ScrollBar {}
        }
        Label {
            Layout.fillWidth: true
            text: page.loading || page.load_error !== "" ? "未取得总数" : "共 " + book_model.count + " 种书目"
        }
    }

    BookInfo {
        id: detail_page
        anchors.fill: parent
        visible: page.show_detail && !page.show_import
        book: page.now_book
        note: page.detail_message
        feedback: page.feedback
        show_success: page.show_success
        onClose_tip: page.feedback = ""
        busy: page.busy
        has_book_id: page.has_book_id
        can_edit: page.can_edit
        can_change: page.can_change_copies
        can_remove: page.can_change_copies && !page.has_borrowed
        onGo_back: page.back_list()
        onAsk_reload: page.load_detail()
        onAsk_edit: {
            if (page.can_edit && !page.busy)
                editor.open_book(page.book_detail)
        }
        onAsk_copies: {
            if (page.can_change_copies && !page.busy)
                copy_box.open_book(page.now_book.id, page.now_book.title)
        }
        onAsk_remove: {
            if (page.can_change_copies && !page.has_borrowed && !page.busy) {
                page.remove_error = ""
                remove_box.open()
            }
        }
    }

    CsvOut {
        id: exporter
        onFinished: function(message, ok) { page.show_success = ok; page.feedback = message }
    }
    Loader {
        id: csv_loader
        anchors.fill: parent
        active: page.show_import
        visible: active
        sourceComponent: Component {
            CsvIn {
                id: csv_page
                onGo_back: {
                    if (csv_page.saving) return
                    let refresh = csv_page.attempted
                    page.show_import = false
                    if (refresh) {
                        page.load_books()
                        kind_list.reload()
                    }
                }
            }
        }
    }

    BookForm {
        id: editor
        parent: Overlay.overlay
        anchors.centerIn: parent
        saving: page.saving
        can_edit: page.can_edit
        categories: kind_list.categories
        onSubmitted: function(body) {
            if (editor.editing)
                page.send_save("PATCH", "/api/v1/books/" + page.now_book.id, body)
            else
                page.send_save("POST", "/api/v1/books", body)
        }
    }

    // 下架会保留历史借阅记录。
    AdminDialog {
        id: remove_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(450, parent.width - 30)
        modal: true
        closePolicy: Popup.NoAutoClose
        title: "确认下架图书"
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: "确定下架《" + (page.now_book.title ?? "") + "》吗？\n\n下架后：\n· 读者不能搜索或借阅该书。\n· 现有可借馆藏不再提供借阅服务。\n· 历史借阅记录仍然保留。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#c45656"; text: "暂不支持重新上架，请谨慎操作。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#b3261e"; text: page.remove_error; visible: text !== "" }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: remove_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: "确认下架"; red_button: true; enabled: !page.busy && page.can_change_copies && !page.has_borrowed; onClicked: page.send_save("DELETE", "/api/v1/books/" + page.now_book.id, null); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    CopyBox {
        id: copy_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        onClosed: {
            if (copy_box.changed) {
                page.feedback = ""
                page.save_tip = ""
                page.reload_detail()
            }
        }
    }
}
