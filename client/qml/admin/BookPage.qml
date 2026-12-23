pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page
    property string detail_request: "" // 图书详情请求
    property string image_request: ""
    property var pending_book: null
    property string write_request: "" // 写操作请求
    property string write_method: "" // （新增POST、修改PATCH、下架DELETE）
    property string keyword: "" // 搜索关键词
    property string now_kind: "" // 当前选中类别

    BookKinds { id: kind_list } // 创建bookkinds实例，组件实例化
    readonly property var kind_choices: {
        let list = [{ label: "全部分类", value: "" }]
        for (let i = 0; i < kind_list.categories.length; i++) {
            let name = kind_list.categories[i]
            list.push({ label: name, value: name })
        }
        return list
    }
    property bool book_loading: false
    property int next_book_page: 1
    property var got_books: [] // 拿到的所有图书数据
    property var now_book: ({})
    property var book_rows: [] // 处理后的书目数据（process_books_data 里生成的 rows）
    property int now_index: -1 // 当前选中在列表中的索引，-1 表示没选中
    // 详情页
    property string detail_message: ""
    property bool show_detail: false
    property bool detail_ready: false
    property bool need_reload: false // 从详情返回列表时是否需要重新加载列表（写操作后置 true）
    property var book_detail: ({}) // 详情接口返回的原始数据（result.body.data）
    property int old_index: -1 // 从详情返回列表时要定位到的索引（滚动位置），open_detail 时记录，process_books_data 里用来 positionViewAtIndex
    readonly property bool can_change_copies:has_book_id && detail_ready && now_book.status === "active"
    readonly property bool can_edit: can_change_copies
    property string load_error: ""
    property string remove_error: ""
    property string feedback: "" // 通用反馈文字（成功/失败提示，显示在 Tips 里）
    property bool show_success: false // 反馈是成功（true）还是失败（false），控制提示颜色
    property bool show_import: false // 是否显示批量导入页
    readonly property bool has_borrowed:now_book.total_copies > now_book.available_copies // 用于有借出的时候不能下架
    readonly property bool loading: book_loading || detail_request !== ""
    readonly property bool saving: image_request !== "" || write_request !== "" || copy_box.saving || exporter.busy || (csv_loader.item !== null && csv_loader.item.saving)
    readonly property bool busy: loading || saving
    readonly property bool has_book_id:now_index >= 0 && Boolean(now_book.id) // 选中了某行

    ListModel { id: book_model }

    function error_text(result) {
        if (result.errorKind === "network")
            return result.message
        if (result.status === 401)
            return "登录失效，请重新登录"
        if (result.status === 403)
            return "没有操作权限"
        if (result.status === 404)
            return "图书不存在，请刷新后重试"
        if (result.code === "RESOURCE_IN_USE")
            return "还有馆藏未归还，暂时不能下架"
        if (result.status === 400 || result.status === 422)
            return "请检查填写的图书信息"
        if (result.status === 409)
            return "图书信息存在冲突，请检查后重试"
        if (result.status >= 500)
            return "服务器暂时异常，请稍后重试"
        return "操作失败，请稍后重试"
    }

    function got_book_page(books, meta) { // 分页回调
        if (!book_loading) return
        for (let i = 0; i < books.length; i++)
            got_books.push(books[i])
        if (next_book_page < meta.total_pages) {
            next_book_page++
            page_timer.start()
            return
        }
        process_books_data(got_books)
        got_books = []
        book_loading = false
    }

    Timer { // 分页定时器，当前回复处理完后，再读取下一批书目。
        id: page_timer
        interval: 1
        onTriggered: book_search.search(page.keyword, page.next_book_page, 100, page.now_kind)
    }

    BookService {
        id: book_search
        onBooksReceived: function(books, meta) {
            console.log("图书数据：", JSON.stringify(books))
            console.log("分页数据：", JSON.stringify(meta)) // 终端打印
            page.got_book_page(books, meta)
        }
        onStateChanged: {
            if (!page.book_loading || book_search.error === "") return
            page.book_load_fail(book_search.error)
        }
    }

    function load_books() { // 图书加载函数
        if (busy) return // 忙碌中不重复加载（防重入）
        next_book_page = 1
        got_books = []
        show_detail = false
        detail_ready = false
        book_detail = ({})
        now_book = ({})
        now_index = -1
        book_rows = []
        load_error = ""
        book_model.clear()
        book_loading = true // 加载
        book_search.search(keyword, 1, 100, now_kind) // 发请求，book_search 是后面创建的 BookService 对象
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
    }

    function process_books_data(books) { // 处理数据
        let rows = [] //  处理后的图书
        for (let i = 0; i < books.length; i++) { // 遍历服务器返回的每一本书
            const book = books[i]
            let id = book.id
            if (id === null || id === undefined)
                id = ""
            id = String(id)
            rows.push({ id: id, title: book.title, author: book.author,
                        isbn: book.isbn, publisher: book.publisher,
                        category: book.category, published_on: book.published_on,
                        description: book.description, status: book.status, // status是状态（正常上架和已下架）
                        cover_url: book.cover_url,
                        published_year: book.published_year,
                        publish_year: book.publish_year,
                        total_copies: book.total_copies, available_copies: book.available_copies })

            let status = "unknown"
            if (book.status === "active" || book.status === "archived")
                status = book.status

            let total
            if (book.total_copies === null || book.total_copies === undefined) {
                total = "暂无"
            } else {
                total = String(book.total_copies)
            }
            let available
            if (book.available_copies === null || book.available_copies === undefined) {
                available = "暂无"
            } else {
                available = String(book.available_copies)
            }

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
                category: String(category)||"",
                total_count: total,
                left_count: available,
                book_status: status
            })
        }
        book_rows = rows // book_rows保存处理完的数据（rows）
        if (old_index >= 0) { // 从详情页返回，回到原来滚动到的位置
            let index = Math.min(old_index, book_model.count - 1)
            old_index = -1
            Qt.callLater(function() { // Qt.callLater() 表示将函数推迟到后续事件处理中执行
                if (index >= 0 && !page.show_detail)
                    book_list.positionViewAtIndex(index, ListView.Beginning) // positionViewAtIndex() 用于将指定索引的记录滚动到可视区域
            })
        }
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
        now_book = book_rows[index]
        show_detail=true
        detail_page.scroll_top() // 详情页滚动到顶部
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
        load_detail()
    }

    function send_write(method, path, body) { // 发送写请求
        if (busy) return
        remove_error = ""
        feedback = ""
        write_method = method
        write_request = ApiClient.request(method, path, {}, body, true)
    }

    function write_book(body) {
        if (editor.editing)
            send_write("PATCH", "/api/v1/books/" + now_book.id, body)
        else
            send_write("POST", "/api/v1/books", body)
    }

    function got_image(result) {
        image_request = ""
        if (result.errorKind === "network") {
            editor.error_message = "封面上传失败：" + result.message
            return
        }
        if (!result.ok || !result.body || !result.body.data || !result.body.data.cover_url) {
            let code = "未收到 HTTP 响应"
            if (result.status > 0) code = "HTTP " + result.status
            if (result.code) code += "，" + result.code

            let reason = "服务器未说明原因"
            if (result.body && result.body.detail) reason = result.body.detail
            else if (result.body && result.body.message) reason = result.body.message
            else if (result.ok) reason = "服务器没有返回封面地址"
            else if (result.errorKind === "json") reason = result.message
            else if (result.status === 401) reason = "请重新登录"
            else if (result.status === 403) reason = "没有上传权限"
            else if (result.status === 404) reason = "找不到封面上传接口"
            else if (result.status === 413) reason = "图片太大，请换一张"
            else if (result.status === 415 || result.status === 422) reason = "请检查图片格式和分辨率"
            else if (result.status === 503) reason = "上传服务暂不可用"
            editor.error_message = "封面上传失败（" + code + "）：" + reason
            return
        }
        // 书目保存失败后再点保存，不用重复上传同一张图片。
        editor.image_address = result.body.data.cover_url
        pending_book.cover_url = editor.image_address
        write_book(pending_book)
        pending_book = null
    }

    function got_detail(result) {
        detail_request = ""
        if (!result.ok || result.status !== 200) {
            detail_message = "详情获取失败：" + error_text(result)
            return
        }
        let book = null
        if (result.body)
            book = result.body.data
        if (!book || String(book.id) !== now_book.id) {
            detail_message = "未取得书目详情"
            return
        }
        let merged = Object.assign({}, now_book, book)
        merged.id = String(book.id)
        now_book = merged
        book_detail = book
        detail_ready = true
        detail_message = ""
    }

    function got_write_result(result) { // 写操作回调
        write_request = ""
        let expected = 200
        if (write_method === "POST") expected = 201
        if (write_method === "DELETE") expected = 204
        if (!result.ok || result.status !== expected) {
            console.warn("[书目写操作]", write_method, "HTTP", result.status, result.code, result.errorKind)
            let message = error_text(result)
            if (result.code === "DUPLICATE_RESOURCE")
                message = "该 ISBN 已存在，请核对后再保存"
            if (result.errorKind === "network" || result.status >= 500) {
                if (result.errorKind === "network")
                    message = "网络连接异常，无法确认操作是否成功。请在网络恢复后刷新图书列表核对。"
                else
                    message += "，请刷新图书列表核对。"
                if (show_detail) {
                    need_reload = true
                    detail_message = "无法确认操作是否成功，请刷新详情核对。"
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
        show_success = true
        if (write_method === "DELETE") {
            feedback = "图书已下架"
            need_reload = false
            old_index = -1
            load_books()
        } else if (write_method === "PATCH") {
            feedback = "图书资料修改成功"
            reload_detail()
        } else {
            feedback = "新增图书成功，可在详情中添加馆藏"
            load_books()
        }
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.image_request !== "" && id === page.image_request)
                page.got_image(result)
            else if (page.detail_request != "" || id === page.detail_request)
                page.got_detail(result)
            else if (page.write_request != "" || id === page.write_request)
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

        Label { text: "图书管理"; font.family: "SimSun"; font.pixelSize: 27; font.bold: true }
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
            AdminButton { text: "新增图书"; onClicked: editor.open_book(null) }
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
            text: "点击书目可查看详情和进行管理操作"
            elide: Text.ElideRight
        }
        Tips { Layout.fillWidth: true; message: page.feedback; success: page.show_success; onDismissed: page.feedback = "" }
        Label { text: "正在导出图书清单…"; visible: exporter.busy }
        Label {
            Layout.alignment: Qt.AlignHCenter
            visible: page.busy && !page.book_loading && !exporter.busy
            text: {
                if (page.loading) return "正在加载图书详情…"
                return "正在保存…"
            }
            color: "#62736b"
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            Flickable {
                id: book_table
                anchors.fill: parent
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: Math.max(width, 940)
                contentHeight: height
                ScrollBar.horizontal: Basic.ScrollBar { policy: ScrollBar.AsNeeded }

                // 表头和书目共用列宽，多出的空间分给书名和作者。
                readonly property real extra: (contentWidth - 940) / 2
                readonly property var widths: [180 + extra, 120 + extra, 160, 130, 70, 70, 80]

                RowLayout {
                    x: 10
                    height: 32
                    spacing: 12
                    Repeater {
                        model: ["书名", "作者", "ISBN", "分类", "馆藏", "可借", "状态"]
                        TableText {
                            required property int index
                            required property string modelData
                            column_width: book_table.widths[index]
                            text: modelData
                            font.bold: true
                            horizontalAlignment: index < 4 ? Text.AlignLeft : Text.AlignHCenter
                        }
                    }
                }
                ListView {
                    id: book_list
                    y: 36
                    width: book_table.contentWidth
                    height: Math.max(0, book_table.height - y - 16)
                    clip: true
                    spacing: 4
                    model: book_model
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
                                return "#e2ede1"
                            } else {
                                return "#eef3eb"
                            }
                        }
                        border.color: {
                            if (page.now_index === index) {
                                return "#305e4d"
                            } else {
                                return "#dce6da"
                            }
                        }
                        radius: 8
                        RowLayout {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12
                            TableText { column_width: book_table.widths[0]; text: book_row.book_title; textFormat: Text.PlainText; font.bold: true }
                            TableText { column_width: book_table.widths[1]; text: book_row.author; textFormat: Text.PlainText }
                            TableText { column_width: book_table.widths[2]; text: book_row.isbn || "暂无"; textFormat: Text.PlainText }
                            TableText { column_width: book_table.widths[3]; text: book_row.category || "暂无"; textFormat: Text.PlainText }
                            TableText { column_width: book_table.widths[4]; text: book_row.total_count; horizontalAlignment: Text.AlignHCenter }
                            TableText { column_width: book_table.widths[5]; text: book_row.left_count; horizontalAlignment: Text.AlignHCenter }
                            TableText {
                                column_width: book_table.widths[6]
                                horizontalAlignment: Text.AlignHCenter
                                text: {
                                    if (book_row.book_status === "active") return "在架"
                                    if (book_row.book_status === "archived") return "已下架"
                                    return "暂无"
                                }
                            }
                        }
                        Label {
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: "›"
                            color: "#62736b"
                            font.pixelSize: 24
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !page.busy
                            onClicked: page.open_detail(book_row.index)
                        }
                    }
                    ScrollBar.vertical: Basic.ScrollBar {}
                }
            }
            Label {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 16
                width: Math.max(0, parent.width - 48)
                visible: page.book_loading || page.load_error !== "" || book_model.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: page.load_error !== "" ? "#c45656" : "#62736b"
                text: {
                    if (page.book_loading) return "正在加载图书…"
                    if (page.load_error !== "") return page.load_error
                    return "暂无匹配的图书"
                }
            }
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
        can_remove: page.can_change_copies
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
            if (!page.can_change_copies || page.busy) return
            page.remove_error = ""
            if (page.has_borrowed)
                page.remove_error = "还有书未归还，不能下架。"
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
            if (editor.image_file == "" || editor.image_address !== "") {
                page.write_book(body)
                return
            }
            page.pending_book = body
            page.image_request = ApiClient.upload_image(editor.image_file)
            if (page.image_request === "") editor.error_message = "无法读取图片，请重新选择"
        }
    }

    AdminDialog { // 下架会保留历史借阅记录。
        id: remove_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(450, parent.width - 30)
        modal: true
        closePolicy: Popup.NoAutoClose
        title: "确认下架图书"
        contentItem: ColumnLayout { // 弹窗内容
            Label {
                Layout.fillWidth: true
                visible: !page.has_borrowed
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: {
                    let title = page.now_book.title
                    if (title === null || title === undefined)
                        title = ""
                    return "确定下架《" + title + "》吗？\n\n下架后读者将无法搜索或借阅这本书。"
                }
            }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#b3261e"; text: page.remove_error; visible: text !== "" }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: remove_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: "确认下架"; red_button: true; visible: !page.has_borrowed; enabled: !(page.busy || !page.can_change_copies || page.has_borrowed); onClicked: page.send_write("DELETE", "/api/v1/books/" + page.now_book.id, null); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }

    CopyBox {
        id: copy_box
        parent: Overlay.overlay
        anchors.centerIn: parent
        onClosed: {
            if (copy_box.changed) {
                page.feedback = ""
                page.reload_detail()
            }
        }
    }
}
