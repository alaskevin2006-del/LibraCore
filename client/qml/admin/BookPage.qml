pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page
    property string detail_request: "" // 图书详情请求
    property string write_request: "" // 写操作请求
    property string write_method: "" // （新增POST、修改PATCH、下架DELETE）
    property string keyword: "" // 搜索关键词
    property string now_kind: "" // 当前选中类别

    BookKinds { id: kind_list } // 创建bookkinds实例
    readonly property var kind_choices: {
        let names = kind_list.categories.slice() // names 是下拉框的选中列表
        if (now_kind !== "" && names.indexOf(now_kind) < 0) // now_kind 不在 names 里面，
            names.push(now_kind)
        let list = [{ label: "全部分类", value: "" }]
        for (let i = 0; i < names.length; i++)
            list.push({ label: names[i], value: names[i] })
        return list
    }
    property bool book_loading: false
    property int next_book_page: 1
    property double book_total: 0
    property var got_books: [] // 拿到的所有图书数据
    property var now_book: ({})
    property var book_rows: [] // 处理后的书目数据（show_books 里生成的 rows）
    property int now_index: -1 // 当前选中在列表中的索引，-1 表示没选中
    // 详情页
    property string detail_message: ""
    property bool show_detail: false
    property bool detail_ready: false
    property bool need_reload: false // 从详情返回列表时是否需要重新加载列表（写操作后置 true）
    property bool detail_old: false // 详情数据是否"过期"，写操作后需要刷新，置 true，过期时一些操作（编辑、改馆藏）被禁止
    property var book_detail: ({}) // 详情接口返回的原始数据（result.body.data）
    property int old_index: -1 // 从详情返回列表时要定位到的索引（滚动位置），open_detail 时记录，show_books 里用来 positionViewAtIndex
    readonly property bool can_change_copies: has_book_id && !detail_old && now_book.status === "active"
    readonly property bool can_edit: has_book_id && detail_ready && !detail_old && now_book.status !== "archived"
    property string load_error: ""
    property string remove_error: ""
    property string feedback: "" // 通用反馈文字（成功/失败提示，显示在 Tips 里）
    property bool show_success: false // 反馈是成功（true）还是失败（false），控制提示颜色
    property string write_tip: "" // 保存成功后的提示文字，先记下，等列表/详情刷新完成（after_reload）再显示成 feedback
    property string list_tip: "" // 列表提示（如"部分书目资料不完整"）？
    property bool show_import: false // 是否显示批量导入页
    readonly property bool has_borrowed: now_book.total_copies > now_book.available_copies // 是否有借出，有的话不能下架
    readonly property bool loading: book_loading || detail_request !== ""
    readonly property bool saving: save_request !== "" || copy_box.saving || exporter.busy || (csv_loader.item && csv_loader.item.saving) || false
    readonly property bool busy: loading || saving
    readonly property bool has_book_id: now_index >= 0 && !!now_book.id

    ListModel { id: book_model }

    function error_text(result) {
        if (result.status === 401) return "请重新登录"
        if (result.status === 403) return "没有权限"
        if (result.code === "RESOURCE_IN_USE") return "还有副本被借出，不能下架"
        return result.message || "请求失败" // ？
    }

    function after_reload(ok) { // 列表/详情刷新完成后调用，处理 write_tip（延迟显示的提示）
        if (write_tip !== "") {
            show_success = ok
            if (ok) {
                feedback = write_tip
            } else {
                feedback = write_tip + "；资料更新失败，请刷新核对"
            }
            write_tip = ""
        }
    }
    function load_books() {
        if (busy) return // 忙碌中不重复加载（防重入）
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
        book_loading = true // 加载
        book_search.search(keyword, 1, 100, now_kind) // 发请求
    }

    function find_books(input) { // 搜索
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
        let has_missing = false // 字段缺失 ？
        let rows = [] //  处理后数据
        for (let i = 0; i < books.length; i++) {
            const book = books[i]
            let id = book.id
            if (id === null || id === undefined)
                id = ""
            id = String(id)
            rows.push({ id: id, title: book.title, author: book.author,
                        isbn: book.isbn, publisher: book.publisher,
                        category: book.category, published_on: book.published_on,
                        description: book.description, status: book.status,
                        cover_url: book.cover_url,
                        published_year: book.published_year,
                        publish_year: book.publish_year,
                        total_copies: book.total_copies, available_copies: book.available_copies })

            let status = "unknown"
            if (book.status === "active" || book.status === "archived")
                status = book.status

            let total
            if (book.total_copies===null){
                total="未知"
            } else {
                total = String(book.total_copies)
            }
            let available
            if (book.available_copies===null) {
                available = "未知"
            } else {
                available = String(book.available_copies)
            }

            if (id === "" || status === "unknown")
                has_missing = true
            let isbn = book.isbn
            if (isbn === null || isbn === undefined)
                isbn = ""
            let category = book.category
            if (category === null || category === undefined)
                category = ""
            book_model.append({ // 往listmodel加一行，用于列表显示
                book_id: id,
                book_title: book.title,
                author: book.author,
                isbn: String(isbn),
                category: String(category),
                total_count: total,
                left_count: available,
                book_status: status
            })
        }
        book_rows = rows // book_rows保存处理完的数据（rows）
        if (old_index >= 0) { // 从详情页返回，回到原来滚动到的位置
            let index = Math.min(old_index, book_model.count - 1)
            old_index = -1
            Qt.callLater(function() {
                if (index >= 0 && !page.show_detail)
                    book_list.positionViewAtIndex(index, ListView.Beginning)
            })
        }
        if (has_missing)
            list_tip = "部分书目资料不完整"
    }

    function got_book_page(books, meta) { // 分页回调
        if (!book_loading) return
        if (next_book_page === 1) {
            book_total = meta.total
        }
        for (let i = 0; i < books.length; i++)
            got_books.push(books[i])
        if (next_book_page < meta.total_pages) {
            next_book_page++
            page_timer.start()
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
            detail_message = "未获得有效的书目ID，无法查看图书详情"
            return
        }
        detail_message = "正在获取完整图书详情…"
        detail_request = ApiClient.request("GET", "/api/v1/books/" + now_book.id, {}, null, true)
    }

    // 先用列表已有的资料打开详情，再请求更多字段。
    function open_detail(index) {
        if (busy || index < 0 || index >= book_rows.length) return
        now_index = index // 记录选中的索引
        old_index = index // 方便回来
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

    function reload_detail() {// 写入后先更新详情，回到列表时再重新查询。
        need_reload = true
        detail_old = true
        load_detail()
    }

    function send_write(method, path, body) { // 发送写请求
        if (busy) return
        remove_error = ""
        feedback = ""
        write_method = method
        write_request = ApiClient.request(method, path, {}, body, true)
    }

    function got_detail(result) {
        detail_request = ""
        if (!result.ok || result.status !== 200) {
            console.warn("[图书详情] HTTP", result.status, result.code, result.errorKind)
            let message = "独立详情未取得：" + error_text(result)
            if (detail_old) {
                message += "。上次资料可能已过期，请刷新核对。"
            } else {
                message += "。当前仅展示此前已取得的资料。"
            }
            detail_message = message
            after_reload(false)
            return
        }
        let book = null
        if (result.body)
            book = result.body.data
        if (!book || String(book.id) !== now_book.id) {
            detail_message = "详情资料不完整，当前展示此前取得的资料。"
            after_reload(false)
            return
        }
        let merged = Object.assign({}, now_book, book)
        merged.id = String(book.id)
        if (detail_old) {
            // 更新后未返回的状态和库存显示为未知，避免沿用旧值。
            const keys = ["status", "total_copies", "available_copies"]
            for (let i = 0; i < keys.length; i++) {
                const key = keys[i]
                if (book[key] === undefined) merged[key] = undefined
            }
        }
        now_book = merged
        book_detail = book
        detail_ready = true
        detail_old = false
        if (book.status === undefined || book.total_copies === undefined || book.available_copies === undefined) {
            detail_message = "部分状态或库存资料缺失。"
        } else {
            detail_message = ""
        }
        after_reload(true)
    }

    function got_write_result(result) {
        write_request = ""
        let expected = 200
        if (write_method === "POST") expected = 201
        if (write_method === "DELETE") expected = 204
        if (!result.ok || result.status !== expected) {
            console.warn("[书目写操作]", write_method, "HTTP", result.status, result.code, result.errorKind)
            let message = error_text(result)
            if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500) {
                message += "；写入结果未确认，请关闭弹窗并刷新核对后再试。"
                if (show_detail) {
                    need_reload = true
                    detail_old = true
                    detail_message = "上次写入结果未确认，请刷新详情。"
                }
            }
            if (write_method === "DELETE")
                remove_error = message
            else
                editor.error_message = message
            return
        }
        editor.close()
        remove_box.close()
        kind_list.reload()
        if (write_method === "DELETE") {
            write_tip = "图书已下架"
            need_reload = false
            old_index = -1
            load_books()
        } else if (write_method === "PATCH") {
            write_tip = "图书资料修改成功"
            reload_detail()
        } else {
            write_tip = "新增图书成功，可在详情中添加馆藏"
            load_books()
        }
    }

    BookService {
        id: book_search
        onBooksReceived: function(books, meta) { page.got_book_page(books, meta) }
        onStateChanged: {
            if (!page.book_loading || book_search.error === "") return
            page.book_load_fail(book_search.error)
        }
    }

    // 当前回复处理完后，再读取下一批书目。
    Timer {
        id: page_timer
        interval: 1
        onTriggered: book_search.search(page.keyword, page.next_book_page, 100, page.now_kind)
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (!(page.detail_request === "" || id !== page.detail_request))
                page.got_detail(result)
            else if (!(page.write_request === "" || id !== page.write_request))
                page.got_write_result(result)
        }
    }

    Component.onCompleted: {
        load_books()
        kind_list.reload()
    }

    ColumnLayout {
        id: list_area
        visible: !(page.show_detail || page.show_import)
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
        Label { text: "暂无匹配的图书"; visible: !(page.loading || page.load_error !== "" || book_model.count !== 0) }

        ListView {
            id: book_list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: book_model
            visible: !(page.load_error !== "" || book_search.loading)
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
                color: {
                    if (page.now_index === index) {
                        return "#e8f3ff"
                    } else {
                        return "#f5f7fa"
                    }
                }
                border.color: {
                    if (page.now_index === index) {
                        return "#409eff"
                    } else {
                        return "#ebeef5"
                    }
                }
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
                        text: {
                            let details = "ISBN：" + (book_row.isbn || "无") + "   分类：" + (book_row.category || "未分类")
                                          + "   馆藏：" + book_row.total_count + "   可借：" + book_row.left_count
                            if (book_row.book_status === "archived") {
                                details += "   已下架"
                            } else if (book_row.book_status === "unknown") {
                                details += "   状态未知"
                            }
                            return details
                        }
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
            text: {
                if (page.loading || page.load_error !== "") {
                    return "未取得总数"
                } else {
                    return "共 " + book_model.count + " 种书目"
                }
            }
        }
    }

    BookInfo {
        id: detail_page
        anchors.fill: parent
        visible: !(!page.show_detail || page.show_import)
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
            if (!page.can_edit || page.busy) return
            editor.open_book(page.book_detail)
        }
        onAsk_copies: {
            if (!page.can_change_copies || page.busy) return
            copy_box.open_book(page.now_book.id, page.now_book.title)
        }
        onAsk_remove: {
            if (!page.can_change_copies || page.has_borrowed || page.busy) return
            page.remove_error = ""
            remove_box.open()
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
                page.send_write("PATCH", "/api/v1/books/" + page.now_book.id, body)
            else
                page.send_write("POST", "/api/v1/books", body)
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
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: {
                    let title = page.now_book.title
                    if (title === null || title === undefined)
                        title = ""
                    return "确定下架《" + title + "》吗？\n\n下架后：\n· 读者不能搜索或借阅该书。\n· 现有可借馆藏不再提供借阅服务。\n· 历史借阅记录仍然保留。"
                }
            }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#c45656"; text: "暂不支持重新上架，请谨慎操作。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#b3261e"; text: page.remove_error; visible: text !== "" }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: remove_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: "确认下架"; red_button: true; enabled: !(page.busy || !page.can_change_copies || page.has_borrowed); onClicked: page.send_write("DELETE", "/api/v1/books/" + page.now_book.id, null); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    CopyBox {
        id: copy_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        onClosed: {
            if (copy_box.changed) {
                page.feedback = ""
                page.write_tip = ""
                page.reload_detail()
            }
        }
    }
}
