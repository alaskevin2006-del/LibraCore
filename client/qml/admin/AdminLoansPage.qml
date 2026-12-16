pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0
import "AdminValidation.js" as Validation

Page {
    id: page
    property string keyword: ""
    property bool directoryReady: false
    property var readerRows: []
    property var loanRows: []
    property string queryError: ""
    property string directoryError: ""
    property string feedback: ""
    property bool success: false
    property bool pendingSuccess: false
    property string writeId: ""
    property var targetLoan: null
    property string formError: ""
    property int currentPage: 1
    property double nowTime: Date.now()
    readonly property bool loading: loanQuery.loading
    readonly property bool saving: writeId !== ""
    readonly property bool busy: loading || saving
    readonly property bool ready: !loading && queryError === "" && loaded
                                  && (keyword === "" || directoryReady)
    property bool loaded: false
    readonly property bool dueKnown: loanRows.every(r => r.status !== "active" || validDue(r))
    // 同名读者可能有多位，保留每一位匹配者的编号。
    readonly property var matchedReaderIds: new Set(readerRows.filter(function(r) {
        return page.matchesReader(r, page.keyword)
    }).map(r => Validation.normalizeId(r.id)))
    readonly property var knownReaderIds: new Set(readerRows.map(r => Validation.normalizeId(r.id)))
    readonly property bool missingReader: directoryReady && loanRows.some(r => !knownReaderIds.has(Validation.normalizeId(r.reader_id)))
    readonly property var visibleRows: loanRows.filter(function(r) {
        if (page.keyword !== "" && (!page.directoryReady || !page.matchedReaderIds.has(Validation.normalizeId(r.reader_id))))
            return false
        let index = statusBox.currentIndex
        if (index === 1) return r.status === "active" && !page.isOverdue(r)
        if (index === 2) return page.isOverdue(r)
        if (index === 3) return r.status === "returned"
        return true
    })
    readonly property int totalPages: Math.ceil(visibleRows.length / 20)
    background: Rectangle { color: "white"; radius: 12 }

    function validDue(row) { return typeof row.due_at === "string" && row.due_at !== "" && !isNaN(new Date(row.due_at).getTime()) }
    function isOverdue(row) { return row.status === "active" && validDue(row) && new Date(row.due_at).getTime() < nowTime }
    function statusText(row) {
        if (row.status === "returned") return "已归还"
        if (!validDue(row)) return "借阅中（应还日期未知）"
        return isOverdue(row) ? "已逾期" : "借阅中"
    }
    function formatTime(value) { let d = new Date(value); return !value ? "—" : isNaN(d.getTime()) ? String(value) : Qt.formatDateTime(d, "yyyy-MM-dd HH:mm") }
    function nameFor(row) {
        let found = readerRows.find(r => Validation.normalizeId(r.id) === Validation.normalizeId(row.reader_id))
        return found ? found.display_name + "（" + found.username + "）" : (row.reader_name || "未提供姓名")
    }
    function loadLoans() {
        if (busy) return
        loaded = false; queryError = ""; loanRows = []; nowTime = Date.now()
        loanQuery.start("/api/v1/loans", {})
    }
    function refreshDirectory() {
        if (directory.loading) return
        directoryReady = false; directoryError = ""; readerRows = []
        directory.start("/api/v1/readers", {})
    }
    function matchesReader(row, term) {
        return row.display_name.toLowerCase().indexOf(term) >= 0
                || row.username.toLowerCase().indexOf(term) >= 0
    }
    function searchReaders() {
        if (busy) return
        keyword = readerInput.text.trim().toLowerCase()
        currentPage = 1
        if (keyword !== "" && !directoryReady && !directory.loading)
            refreshDirectory()
    }
    function finishRefresh(ok) {
        if (pendingSuccess) { success = ok; feedback = ok ? "归还成功" : "归还已确认，但列表更新失败，请刷新"; pendingSuccess = false }
    }
    AdminPagedQuery {
        id: directory
        onCompleted: function(rows) {
            if (!rows.every(r => typeof r.display_name === "string" && typeof r.username === "string")) { page.directoryError = "读者资料不完整，无法按姓名查询"; return }
            page.readerRows = rows
            page.directoryReady = true
            page.currentPage = Math.max(1, Math.min(page.currentPage, page.totalPages))
        }
        onFailed: function(message) { page.directoryError = message; page.readerRows = []; page.directoryReady = false }
    }
    AdminPagedQuery {
        id: loanQuery
        onCompleted: function(rows) {
            for (let r of rows) {
                let rid = Validation.normalizeId(r.reader_id)
                if (!rid || ["active","returned"].indexOf(r.status) < 0) {
                    page.queryError = "借阅记录与查询条件不一致"; page.finishRefresh(false); return
                }
            }
            page.loanRows = rows; page.loaded = true; page.currentPage = Math.max(1, Math.min(page.currentPage, page.totalPages))
            if (page.pendingSuccess && !rows.some(r => Validation.normalizeId(r.id) === Validation.normalizeId(page.targetLoan.id) && r.status === "returned")) { page.pendingSuccess = false; page.success = false; page.feedback = "服务器已确认归还，但最新列表未显示对应归还记录，请核对" }
            page.finishRefresh(true)
        }
        onFailed: function(message) { page.queryError = message; page.finishRefresh(false) }
    }
    function openReturn(row) { if (busy || !ready || row.status !== "active") return; targetLoan = row; formError = ""; returnDialog.open() }
    function returnLoan() {
        if (busy || !targetLoan || targetLoan.status !== "active") return
        let id = Validation.normalizeId(targetLoan.id)
        if (!id) return
        formError = ""; writeId = ApiClient.request("POST", "/api/v1/loans/" + id + "/return", {}, null, true)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.writeId === "" || id !== page.writeId) return
            page.writeId = ""
            let row = result.body ? result.body.data : null
            if (result.ok && result.status === 200 && row && Validation.normalizeId(row.id) === Validation.normalizeId(page.targetLoan.id) && row.status === "returned" && row.returned_at) {
                returnDialog.close(); page.pendingSuccess = true; page.loadLoans(); return
            }
            if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || result.status === 409 || (result.status >= 200 && result.status < 300)) {
                returnDialog.close(); page.success = false; page.feedback = "归还结果需要核对，请查看最新借阅状态"; page.loadLoans(); return
            }
            page.formError = loanQuery.errorText(result)
        }
    }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: { page.nowTime = Date.now(); page.currentPage = Math.max(1, Math.min(page.currentPage, page.totalPages)) } }
    Component.onCompleted: { loadLoans(); refreshDirectory() }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 20; spacing: 10
        Label {
            text: "借阅管理"; font.pixelSize: 24; font.bold: true
            Layout.fillWidth: true
            Layout.minimumHeight: 36; Layout.preferredHeight: 36; Layout.maximumHeight: 36
            verticalAlignment: Text.AlignVCenter
        }
        RowLayout {
            Layout.fillWidth: true; enabled: !page.busy
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            spacing: 8
            AdminField {
                id: readerInput; Layout.fillWidth: true; Layout.fillHeight: true
                placeholderText: "搜索读者姓名或账号"; maximumLength: 100
                onAccepted: page.searchReaders()
            }
            ComboBox {
                id: statusBox; model: ["全部状态", "借阅中", "已逾期", "已归还"]
                Layout.preferredWidth: 140; Layout.fillHeight: true
                onActivated: page.currentPage = 1
            }
            AdminButton { text: "搜索"; primaryAction: true; Layout.fillHeight: true; onClicked: page.searchReaders() }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            spacing: 8
            AdminButton { text: "刷新"; Layout.fillHeight: true; enabled: !page.busy; onClicked: { page.loadLoans(); page.refreshDirectory() } }
            Item { Layout.fillWidth: true }
        }
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            Flickable {
                id: loansTable
                anchors.fill: parent
                clip: true; flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: Math.max(width, 1050); contentHeight: height
                readonly property int leftInset: 10
                readonly property int rightInset: 18
                readonly property int columnGap: 10
                readonly property int dateWidth: 130
                readonly property int stateWidth: 115
                readonly property int actionWidth: 112
                readonly property int freeWidth: Math.floor(contentWidth - leftInset - rightInset - 6 * columnGap - 3 * dateWidth - stateWidth - actionWidth)
                readonly property int bookWidth: Math.floor(freeWidth * 0.55)
                readonly property int readerWidth: freeWidth - bookWidth
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                ColumnLayout {
                    width: loansTable.contentWidth
                    height: Math.max(0, loansTable.height - (loansTable.contentWidth > loansTable.width ? 14 : 0))
                    spacing: 4
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: loansTable.leftInset; anchors.rightMargin: loansTable.rightInset
                            spacing: loansTable.columnGap
                            AdminTableLabel {
                                columnWidth: loansTable.bookWidth
                                text: "图书名称"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            AdminTableLabel {
                                columnWidth: loansTable.readerWidth
                                text: "读者"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            AdminTableLabel {
                                columnWidth: loansTable.dateWidth
                                text: "借阅时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            AdminTableLabel {
                                columnWidth: loansTable.dateWidth
                                text: "应还时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            AdminTableLabel {
                                columnWidth: loansTable.dateWidth
                                text: "归还时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            AdminTableLabel {
                                columnWidth: loansTable.stateWidth
                                text: "状态"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            AdminTableLabel {
                                columnWidth: loansTable.actionWidth
                                text: "操作"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                    ListView {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4
                        model: page.ready ? page.visibleRows.slice((page.currentPage - 1) * 20, page.currentPage * 20) : []
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: ListView.view.width; height: 76; radius: 6; color: "#f5f7fa"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: loansTable.leftInset; anchors.rightMargin: loansTable.rightInset
                                anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: loansTable.columnGap
                                AdminTableLabel {
                                    columnWidth: loansTable.bookWidth
                                    text: row.modelData.title || "未提供书名"
                                    horizontalAlignment: Text.AlignLeft
                                    textFormat: Text.PlainText
                                    font.bold: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                }
                                AdminTableLabel {
                                    columnWidth: loansTable.readerWidth
                                    text: page.nameFor(row.modelData)
                                    horizontalAlignment: Text.AlignLeft
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                }
                                AdminTableLabel {
                                    columnWidth: loansTable.dateWidth
                                    text: page.formatTime(row.modelData.borrowed_at)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                AdminTableLabel {
                                    columnWidth: loansTable.dateWidth
                                    text: page.formatTime(row.modelData.due_at)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                AdminTableLabel {
                                    columnWidth: loansTable.dateWidth
                                    text: row.modelData.status === "active" ? "未归还" : page.formatTime(row.modelData.returned_at)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                AdminTableLabel {
                                    columnWidth: loansTable.stateWidth
                                    text: page.statusText(row.modelData)
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    color: page.isOverdue(row.modelData) ? "#c45656" : "#27834b"
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                }
                                Item { Layout.minimumWidth: loansTable.actionWidth; Layout.preferredWidth: loansTable.actionWidth; Layout.maximumWidth: loansTable.actionWidth; Layout.fillHeight: true
                                    AdminButton { anchors.centerIn: parent; text: "办理归还"; visible: row.modelData.status === "active"; enabled: !page.busy; primaryAction: true; onClicked: page.openReturn(row.modelData) }
                                    Label { anchors.centerIn: parent; text: "—"; color: "#909399"; visible: row.modelData.status === "returned" }
                                }
                            }
                        }
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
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
                text: page.loading ? "正在加载借阅记录…" : page.queryError !== "" ? page.queryError : page.keyword !== "" && !page.directoryReady ? (directory.loading ? "正在加载读者名单…" : "读者搜索暂不可用：" + page.directoryError) : page.ready && page.visibleRows.length === 0 ? "暂无符合条件的借阅记录" : ""
                color: !page.loading && (page.queryError !== "" || (page.keyword !== "" && !page.directoryReady && page.directoryError !== "")) ? "#c45656" : "#909399"
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 64; Layout.preferredHeight: 64; Layout.maximumHeight: 64
            spacing: 12
            AdminPagination {
                enabled: page.ready && !page.busy
                currentPage: page.currentPage
                totalPages: page.totalPages
                ready: page.ready
                summary: page.ready ? "共 " + page.visibleRows.length + " 条记录" : ""
                onPageRequested: function(pageNumber) { page.currentPage = pageNumber }
            }
            ScrollView {
                id: statusScroll
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.minimumWidth: 0
                clip: true
                contentWidth: availableWidth
                contentHeight: statusContent.implicitHeight
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AsNeeded
                ColumnLayout {
                    id: statusContent
                    width: Math.max(0, statusScroll.availableWidth)
                    spacing: 4
                    AdminNotice { Layout.fillWidth: true; message: page.feedback; success: page.success; onDismissed: page.feedback = "" }
                    Label { Layout.fillWidth: true; visible: page.directoryError !== "" && page.keyword === ""; text: "读者搜索暂不可用：" + page.directoryError; color: "#c45656"; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                    Label { Layout.fillWidth: true; visible: directory.loading && page.keyword === ""; text: "正在加载读者名单…"; color: "#909399"; wrapMode: Text.Wrap }
                    Label { Layout.fillWidth: true; visible: page.ready && page.keyword !== "" && page.missingReader; text: "部分借阅记录缺少对应读者资料，搜索结果可能不完整。"; color: "#c45656"; wrapMode: Text.Wrap }
                    Label { Layout.fillWidth: true; visible: page.ready && !page.dueKnown; text: "部分记录缺少有效应还日期，逾期统计可能不完整。"; color: "#c45656"; wrapMode: Text.Wrap }
                }
            }
        }
    }
    AdminDialog {
        id: returnDialog
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(460, parent.width - 30); title: "确认归还"; closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; textFormat: Text.PlainText; wrapMode: Text.Wrap; text: page.targetLoan ? "确认办理《" + (page.targetLoan.title || "该图书") + "》的归还？\n读者：" + page.nameFor(page.targetLoan) : "" }
            Label { Layout.fillWidth: true; visible: page.formError !== ""; text: page.formError; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: returnDialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: page.saving ? "归还中…" : "确认归还"; primaryAction: true; enabled: !page.busy; onClicked: page.returnLoan(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
}
