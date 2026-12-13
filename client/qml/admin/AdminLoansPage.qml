pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page

    // 请求状态、分页和选择
    property string queryId: ""
    property string writeId: ""
    readonly property bool loading: queryId !== ""
    readonly property bool saving: writeId !== ""
    readonly property bool busy: loading || saving
    property var loanRows: []
    property int selectedIndex: -1
    property int currentPage: 1
    property int requestedPage: 1
    property int totalPages: 0
    property int totalLoans: 0
    property string readerFilter: ""
    // 从读者管理进入时，预先填入读者 ID
    property string initialReaderId: ""
    property string statusFilter: ""
    property string queryError: ""
    property string feedback: ""
    readonly property var selectedLoan: selectedIndex >= 0 && selectedIndex < loanRows.length
                                        ? loanRows[selectedIndex] : null

    // 保留 BIGINT 字符串 ID，仅兼容可精确表示的数字
    function normalizeId(value) {
        if (typeof value === "string" && /^[1-9][0-9]*$/.test(value))
            return value
        if (typeof value === "number" && Number.isSafeInteger(value) && value > 0)
            return String(value)
        return ""
    }

    function errorText(result) {
        if (result.status === 401) return "请先使用真实管理员账号登录"
        if (result.status === 403) return "当前账号没有管理员权限"
        if (result.status === 404 || result.status === 405)
            return "接口或资源待联调（HTTP " + result.status + "）"
        if (result.code === "ALREADY_RETURNED") return "该记录已归还，请刷新列表"
        if (result.body && result.body.detail) return String(result.body.detail)
        return result.message || "请求失败"
    }

    function formatTime(value) {
        if (!value) return "未提供"
        let date = new Date(value)
        if (isNaN(date.getTime())) return String(value)
        return Qt.formatDateTime(date, "yyyy-MM-dd HH:mm")
    }

    function isOverdue(loan) {
        if (loan.status !== "active" || !loan.dueAt) return false
        let due = new Date(loan.dueAt)
        return !isNaN(due.getTime()) && due.getTime() < Date.now()
    }

    function statusText(loan) {
        if (loan.status === "returned") return "已归还"
        if (loan.status === "active") {
            if (isOverdue(loan)) return "已逾期"
            return "借阅中"
        }
        return "状态未知"
    }

    // 查询和筛选借阅记录
    function loadLoans(pageNumber) {
        if (busy) return
        requestedPage = pageNumber
        selectedIndex = -1
        loanRows = []
        queryError = ""
        let query = { page: pageNumber, page_size: 20 }
        if (readerFilter !== "") query.reader_id = readerFilter
        if (statusFilter !== "") query.status = statusFilter
        queryId = ApiClient.request("GET", "/api/v1/loans", query, null, true)
    }

    function searchLoans() {
        if (busy) return
        let readerId = readerInput.text.trim()
        if (readerId !== "" && normalizeId(readerId) === "") {
            feedback = "读者 ID 必须是正整数"
            return
        }
        readerFilter = readerId
        statusFilter = ""
        if (statusBox.currentIndex === 1) statusFilter = "active"
        if (statusBox.currentIndex === 2) statusFilter = "returned"
        feedback = ""
        loadLoans(1)
    }

    // 只展示服务器返回的数据
    function showLoans(body) {
        if (!body || !body.data || !body.meta || typeof body.data === "string"
                || !Number.isInteger(body.data.length) || body.data.length < 0) {
            queryError = "借阅列表响应格式不一致，待联调"
            return
        }
        let meta = body.meta
        if (!Number.isInteger(meta.page) || meta.page < 1
                || !Number.isInteger(meta.total_pages) || meta.total_pages < 0
                || !Number.isInteger(meta.total) || meta.total < 0) {
            queryError = "借阅分页数据格式不正确，待联调"
            return
        }
        let rows = []
        for (let i = 0; i < body.data.length; i++) {
            let loan = body.data[i]
            if (!loan || typeof loan !== "object") {
                queryError = "借阅记录格式不正确，待联调"
                return
            }
            rows.push({
                loanId: normalizeId(loan.id),
                copyId: normalizeId(loan.copy_id),
                readerId: normalizeId(loan.reader_id),
                title: String(loan.title ?? ""),
                readerName: String(loan.reader_name ?? ""),
                status: String(loan.status ?? ""),
                borrowedAt: String(loan.borrowed_at ?? ""),
                dueAt: String(loan.due_at ?? ""),
                returnedAt: String(loan.returned_at ?? "")
            })
        }
        loanRows = rows
        currentPage = meta.page
        totalPages = meta.total_pages
        totalLoans = meta.total
        if (rows.length > 0) console.log("[借阅字段]", Object.keys(body.data[0]).join(", "))
        console.log("[借阅列表] 当前页", rows.length, "条")
    }

    // 只允许归还有有效 ID 的未归还记录
    function canReturn() {
        if (!selectedLoan) return false
        return !busy && queryError === "" && selectedLoan.loanId !== ""
                && selectedLoan.status === "active"
    }

    function returnLoan() {
        if (!canReturn()) return
        feedback = ""
        let path = "/api/v1/loans/" + selectedLoan.loanId + "/return"
        writeId = ApiClient.request("POST", path, {}, null, true)
    }

    // 按请求编号处理响应，避免混入其他页面请求
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.queryId !== "" && id === page.queryId) {
                page.queryId = ""
                if (!result.ok || result.status !== 200) {
                    page.queryError = page.errorText(result)
                    console.warn("[借阅查询] HTTP", result.status, result.code)
                    return
                }
                page.showLoans(result.body)
                return
            }
            if (page.writeId === "" || id !== page.writeId) return
            page.writeId = ""
            if (!result.ok || result.status !== 200) {
                page.feedback = page.errorText(result)
                console.warn("[办理归还] HTTP", result.status, result.code)
                if (result.errorKind === "network" || result.errorKind === "json"
                        || result.status === 409 || result.status >= 500) {
                    page.feedback += "；请核对最新借阅状态"
                    page.loadLoans(page.currentPage)
                }
                return
            }
            let loan = result.body ? result.body.data : null
            if (!loan || !page.selectedLoan
                    || page.normalizeId(loan.id) !== page.selectedLoan.loanId
                    || loan.status !== "returned" || !loan.returned_at) {
                page.feedback = "归还响应未能确认结果，请核对记录"
                page.loadLoans(page.currentPage)
                return
            }
            page.feedback = "归还成功，正在刷新借阅记录"
            page.loadLoans(1)
        }
    }

    Component.onCompleted: {
        readerInput.text = initialReaderId
        readerFilter = initialReaderId
        loadLoans(1)
    }

    // 页面布局
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 10
        Label { text: "借阅管理"; font.pixelSize: 24; font.bold: true }
        Label { text: "查询借阅记录并办理图书归还" }
        RowLayout {
            Layout.fillWidth: true
            enabled: !page.busy
            AdminField {
                id: readerInput
                Layout.fillWidth: true
                placeholderText: "读者 ID（可留空）"
                maximumLength: 20
                onAccepted: page.searchLoans()
            }
            ComboBox { id: statusBox; model: ["全部状态", "借阅中", "已归还"] }
            AdminButton { primaryAction: true; text: "查询"; onClicked: page.searchLoans() }
            AdminButton {
                text: "重置"
                onClicked: {
                    readerInput.clear()
                    statusBox.currentIndex = 0
                    page.searchLoans()
                }
            }
        }
        RowLayout {
            AdminButton { primaryAction: true; text: "办理归还"; enabled: page.canReturn(); onClicked: returnDialog.open() }
            AdminButton {
                text: "刷新"
                enabled: !page.busy
                onClicked: { page.feedback = ""; page.loadLoans(page.requestedPage) }
            }
        }
        Label {
            text: page.selectedLoan ? "已选借阅记录：" + (page.selectedLoan.loanId || "缺少有效 ID")
                                    : "请选择需要管理的借阅记录"
        }
        BusyIndicator { running: page.busy; visible: running; Layout.alignment: Qt.AlignHCenter }
        Label { Layout.fillWidth: true; text: page.feedback; visible: text !== ""; wrapMode: Text.Wrap }
        Label { Layout.fillWidth: true; text: page.queryError; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
        AdminButton { text: "重试查询"; visible: page.queryError !== ""; enabled: !page.busy; onClicked: page.loadLoans(page.requestedPage) }
        Label { text: "暂无匹配的借阅记录"; visible: !page.busy && page.queryError === "" && page.loanRows.length === 0 }

        // 借阅记录列表
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: page.loanRows
            delegate: Rectangle {
                id: loanRow
                required property int index
                required property var modelData
                width: ListView.view.width
                height: Math.max(136, rowContent.implicitHeight + 20)
                radius: 6
                color: page.selectedIndex === loanRow.index ? "#e8f3ff" : "#f5f7fa"
                border.color: page.selectedIndex === loanRow.index ? "#409eff" : "#ebeef5"
                ColumnLayout {
                    id: rowContent
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            color: "#303133"
                            font.bold: true
                            elide: Text.ElideRight
                            text: loanRow.modelData.title || "馆藏副本 ID：" + (loanRow.modelData.copyId || "未提供")
                        }
                        Label {
                            text: page.statusText(loanRow.modelData)
                            color: page.isOverdue(loanRow.modelData) ? "#b3261e" : "#2e6b57"
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        color: "#303133"
                        elide: Text.ElideRight
                        text: "读者：" + (loanRow.modelData.readerName || loanRow.modelData.readerId || "未提供")
                              + "    记录 ID：" + (loanRow.modelData.loanId || "未提供")
                    }
                    Label { color: "#303133"; text: "借阅时间：" + page.formatTime(loanRow.modelData.borrowedAt) }
                    Label { color: "#303133"; text: "应还时间：" + page.formatTime(loanRow.modelData.dueAt) }
                    Label {
                        color: "#303133"
                        text: "实际归还：" + (loanRow.modelData.returnedAt ? page.formatTime(loanRow.modelData.returnedAt)
                                              : loanRow.modelData.status === "active" ? "未归还" : "未提供")
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !page.busy
                    onClicked: { page.selectedIndex = loanRow.index; page.feedback = "" }
                }
            }
            ScrollBar.vertical: ScrollBar {}
        }
        RowLayout {
            Layout.fillWidth: true
            enabled: !page.busy && page.queryError === ""
            AdminButton { text: "上一页"; enabled: page.currentPage > 1; onClicked: page.loadLoans(page.currentPage - 1) }
            Label { text: page.queryError !== "" ? "未取得页码" : page.totalPages === 0 ? "0 / 0" : page.currentPage + " / " + page.totalPages }
            AdminButton { text: "下一页"; enabled: page.currentPage < page.totalPages; onClicked: page.loadLoans(page.currentPage + 1) }
            Label { Layout.fillWidth: true; text: page.queryError !== "" ? "未取得记录总数" : "共 " + page.totalLoans + " 条记录" }
        }
    }

    // 归还前二次确认
    AdminDialog {
        id: returnDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(450, parent.width - 30)
        title: "确认归还"
        modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Label {
            wrapMode: Text.Wrap
            text: page.selectedLoan ? "确认办理该借阅记录的归还？\n\n借阅记录 ID：" + page.selectedLoan.loanId : "未选择借阅记录"
        }
        onAccepted: page.returnLoan()
    }
}
