pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page
    property string keyword: ""
    property bool readers_ready: false
    property var reader_rows: []
    property var loan_rows: []
    property string load_error: ""
    property string reader_error: ""
    property string feedback: ""
    property bool success: false
    property bool save_tip: false
    property string save_request: ""
    property var now_loan: null
    property string form_error: ""
    property double now_time: Date.now()
    readonly property bool loading: loan_query.loading
    readonly property bool saving: save_request !== ""
    readonly property bool busy: loading || saving
    readonly property bool ready: !loading && load_error === "" && loaded
                                  && (keyword === "" || readers_ready)
    property bool loaded: false
    readonly property bool dates_known: loan_rows.every(item => item.status !== "active" || has_date(item))
    // 同名读者可能有多位，保留每一位匹配者的编号。
    function reader_match(row, term) {
        return (row.display_name || "").toLowerCase().includes(term)
                || (row.username || "").toLowerCase().includes(term)
    }
    readonly property var found_ids: new Set(reader_rows.filter(function(item) {
        return page.reader_match(item, page.keyword)
    }).map(item => String(item.id)))
    readonly property var reader_ids: new Set(reader_rows.map(item => String(item.id)))
    readonly property bool no_reader: readers_ready && loan_rows.some(item => !reader_ids.has(String(item.reader_id)))
    readonly property var show_rows: loan_rows.filter(function(item) {
        if (page.keyword !== "" && (!page.readers_ready || !page.found_ids.has(String(item.reader_id))))
            return false
        let index = status_box.currentIndex
        if (index === 1) return item.status === "active" && !page.is_late(item)
        if (index === 2) return page.is_late(item)
        if (index === 3) return item.status === "returned"
        return true
    })
    background: Rectangle { color: "#fffefa"; radius: 12 }

    function has_date(row) { return typeof row.due_at === "string" && row.due_at !== "" && !isNaN(new Date(row.due_at).getTime()) }
    function is_late(row) { return row.status === "active" && has_date(row) && new Date(row.due_at).getTime() < now_time }
    function status_text(row) {
        if (row.status === "returned") return "已归还"
        if (!has_date(row)) return "借阅中（应还日期未知）"
        return is_late(row) ? "已逾期" : "借阅中"
    }
    function show_time(value) {
        if (!value) return "—"
        const date = new Date(value)
        if (isNaN(date.getTime())) return String(value)
        return Qt.formatDateTime(date, "yyyy-MM-dd HH:mm")
    }
    function reader_name(row) {
        let found = reader_rows.find(item => String(item.id) === String(row.reader_id))
        return found ? found.display_name + "（" + found.username + "）" : (row.reader_name || "未提供姓名")
    }
    function load_loans() {
        if (busy) return
        loaded = false
        load_error = ""
        loan_rows = []
        now_time = Date.now()
        loan_query.start("/api/v1/loans")
    }
    function load_reader_list() {
        if (directory.loading) return
        readers_ready = false
        reader_error = ""
        reader_rows = []
        directory.start("/api/v1/readers")
    }
    function find_readers(input) {
        if (busy) return
        keyword = input.toLowerCase()
        loan_list.positionViewAtBeginning()
        if (keyword !== "" && !readers_ready && !directory.loading)
            load_reader_list()
    }
    function after_reload(ok) {
        if (save_tip) { success = ok; feedback = ok ? "归还成功" : "归还已确认，但列表更新失败，请刷新"; save_tip = false }
    }
    PageQuery {
        id: directory
        onCompleted: function(rows) {
            page.reader_rows = rows
            page.readers_ready = true
        }
        onFailed: function(message) { page.reader_error = message; page.reader_rows = []; page.readers_ready = false }
    }
    PageQuery {
        id: loan_query
        onCompleted: function(rows) {
            page.loan_rows = rows
            page.loaded = true
            page.after_reload(true)
        }
        onFailed: function(message) { page.load_error = message; page.after_reload(false) }
    }
    function open_return(row) {
        if (busy || !ready || row.status !== "active") return
        now_loan = row
        form_error = ""
        return_box.open()
    }
    function give_back() {
        if (busy || !now_loan || now_loan.status !== "active") return
        const id = now_loan.id
        if (!id) return
        form_error = ""; save_request = ApiClient.request("POST", "/api/v1/loans/" + id + "/return", {}, null, true)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.save_request === "" || id !== page.save_request) return
            page.save_request = ""
            let row = result.body ? result.body.data : null
            if (result.ok && result.status === 200 && row && String(row.id) === String(page.now_loan.id) && row.status === "returned") {
                return_box.close(); page.save_tip = true; page.load_loans(); return
            }
            if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || result.status === 409 || (result.status >= 200 && result.status < 300)) {
                return_box.close(); page.success = false; page.feedback = "归还结果需要核对，请查看最新借阅状态"; page.load_loans(); return
            }
            page.form_error = loan_query.error_text(result)
        }
    }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: page.now_time = Date.now() }
    Component.onCompleted: { load_loans(); load_reader_list() }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 20; spacing: 10
        Label {
            text: "借阅管理"; font.family: "SimSun"; font.pixelSize: 27; font.bold: true
            Layout.fillWidth: true
            Layout.minimumHeight: 36; Layout.preferredHeight: 36; Layout.maximumHeight: 36
            verticalAlignment: Text.AlignVCenter
        }
        RowLayout {
            Layout.fillWidth: true; enabled: !page.busy
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            FindBar {
                id: loan_find
                Layout.fillWidth: true; Layout.fillHeight: true
                placeholderText: "搜索读者姓名或账号"
                onSearchRequested: function(keyword) { page.find_readers(keyword) }

                ComboBox {
                    id: status_box; model: ["全部状态", "借阅中", "已逾期", "已归还"]
                    Layout.preferredWidth: 140; Layout.fillHeight: true
                    onActivated: loan_list.positionViewAtBeginning()
                }
            }
            AdminButton {
                text: "重置"
                Layout.fillHeight: true
                onClicked: {
                    loan_find.keyword = ""
                    status_box.currentIndex = 0
                    loan_find.submitSearch()
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            spacing: 8
            AdminButton { text: "刷新"; Layout.fillHeight: true; enabled: !page.busy; onClicked: { page.load_loans(); page.load_reader_list() } }
            Item { Layout.fillWidth: true }
        }
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            Flickable {
                id: loan_table
                anchors.fill: parent
                clip: true; flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: Math.max(width, 1050); contentHeight: height
                readonly property int left_gap: 10
                readonly property int right_gap: 18
                readonly property int column_gap: 10
                readonly property int date_width: 130
                readonly property int state_width: 115
                readonly property int button_width: 112
                readonly property int free_width: Math.floor(contentWidth - left_gap - right_gap - 6 * column_gap - 3 * date_width - state_width - button_width)
                readonly property int book_width: Math.floor(free_width * 0.55)
                readonly property int reader_width: free_width - book_width
                ScrollBar.horizontal: Basic.ScrollBar { policy: ScrollBar.AsNeeded }
                ColumnLayout {
                    width: loan_table.contentWidth
                    height: Math.max(0, loan_table.height - (loan_table.contentWidth > loan_table.width ? 14 : 0))
                    spacing: 4
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: loan_table.left_gap; anchors.rightMargin: loan_table.right_gap
                            spacing: loan_table.column_gap
                            TableText {
                                column_width: loan_table.book_width
                                text: "图书名称"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            TableText {
                                column_width: loan_table.reader_width
                                text: "读者"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            TableText {
                                column_width: loan_table.date_width
                                text: "借阅时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            TableText {
                                column_width: loan_table.date_width
                                text: "应还时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            TableText {
                                column_width: loan_table.date_width
                                text: "归还时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            TableText {
                                column_width: loan_table.state_width
                                text: "状态"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            TableText {
                                column_width: loan_table.button_width
                                text: "操作"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                    ListView {
                        id: loan_list
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4
                        model: page.ready ? page.show_rows : []
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: ListView.view.width; height: 76; radius: 8; color: "#eef3eb"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: loan_table.left_gap; anchors.rightMargin: loan_table.right_gap
                                anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: loan_table.column_gap
                                TableText {
                                    column_width: loan_table.book_width
                                    text: row.modelData.title || "未提供书名"
                                    horizontalAlignment: Text.AlignLeft
                                    textFormat: Text.PlainText
                                    font.bold: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                }
                                TableText {
                                    column_width: loan_table.reader_width
                                    text: page.reader_name(row.modelData)
                                    horizontalAlignment: Text.AlignLeft
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                }
                                TableText {
                                    column_width: loan_table.date_width
                                    text: page.show_time(row.modelData.borrowed_at)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                TableText {
                                    column_width: loan_table.date_width
                                    text: page.show_time(row.modelData.due_at)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                TableText {
                                    column_width: loan_table.date_width
                                    text: row.modelData.status === "active" ? "未归还" : page.show_time(row.modelData.returned_at)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                TableText {
                                    column_width: loan_table.state_width
                                    text: page.status_text(row.modelData)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    color: page.is_late(row.modelData) ? "#c45656" : "#305e4d"
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                }
                                Item { Layout.minimumWidth: loan_table.button_width; Layout.preferredWidth: loan_table.button_width; Layout.maximumWidth: loan_table.button_width; Layout.fillHeight: true
                                    AdminButton { anchors.centerIn: parent; text: "办理归还"; visible: row.modelData.status === "active"; enabled: !page.busy; main_button: true; onClicked: page.open_return(row.modelData) }
                                    Label { anchors.centerIn: parent; text: "—"; color: "#62736b"; visible: row.modelData.status === "returned" }
                                }
                            }
                        }
                        ScrollBar.vertical: Basic.ScrollBar { policy: ScrollBar.AsNeeded }
                    }
                }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 16
                width: Math.max(0, parent.width - 48)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                visible: !(page.ready) || text !== ""
                text: page.loading ? "正在加载借阅记录…" : page.load_error !== "" ? page.load_error : page.keyword !== "" && !page.readers_ready ? (directory.loading ? "正在加载读者名单…" : "读者搜索暂不可用：" + page.reader_error) : page.ready && page.show_rows.length === 0 ? "暂无符合条件的借阅记录" : ""
                color: !page.loading && (page.load_error !== "" || (page.keyword !== "" && !page.readers_ready && page.reader_error !== "")) ? "#c45656" : "#62736b"
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 64; Layout.preferredHeight: 64; Layout.maximumHeight: 64
            spacing: 12
            Label {
                text: page.ready ? "共 " + page.show_rows.length + " 条记录" : "未取得总数"
            }
            Basic.ScrollView {
                id: tip_scroll
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.minimumWidth: 0
                clip: true
                contentWidth: availableWidth
                contentHeight: tip_content.implicitHeight
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AsNeeded
                ColumnLayout {
                    id: tip_content
                    width: Math.max(0, tip_scroll.availableWidth)
                    spacing: 4
                    Tips { Layout.fillWidth: true; message: page.feedback; success: page.success; onDismissed: page.feedback = "" }
                    Label { Layout.fillWidth: true; visible: page.reader_error !== "" && page.keyword === ""; text: "读者搜索暂不可用：" + page.reader_error; color: "#c45656"; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                    Label { Layout.fillWidth: true; visible: directory.loading && page.keyword === ""; text: "正在加载读者名单…"; color: "#62736b"; wrapMode: Text.Wrap }
                    Label { Layout.fillWidth: true; visible: page.ready && page.keyword !== "" && page.no_reader; text: "部分借阅记录缺少对应读者资料，搜索结果可能不完整。"; color: "#c45656"; wrapMode: Text.Wrap }
                    Label { Layout.fillWidth: true; visible: page.ready && !page.dates_known; text: "部分记录缺少有效应还日期，逾期统计可能不完整。"; color: "#c45656"; wrapMode: Text.Wrap }
                }
            }
        }
    }
    AdminDialog {
        id: return_box
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(460, parent.width - 30); title: "确认归还"; closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; textFormat: Text.PlainText; wrapMode: Text.Wrap; text: page.now_loan ? "确认办理《" + (page.now_loan.title || "该图书") + "》的归还？\n读者：" + page.reader_name(page.now_loan) : "" }
            Label { Layout.fillWidth: true; visible: page.form_error !== ""; text: page.form_error; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: return_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: page.saving ? "归还中…" : "确认归还"; main_button: true; enabled: !page.busy; onClicked: page.give_back(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
}
