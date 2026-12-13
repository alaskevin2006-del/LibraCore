pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

AdminDialog {
    id: dialog
    title: "馆藏管理 · " + bookTitle
    width: Math.min(720, parent.width - 30)
    height: Math.min(540, parent.height - 30)
    modal: true
    closePolicy: Popup.NoAutoClose

    // 当前书目、分页、选中副本与请求状态
    property string bookId: ""
    property string bookTitle: ""
    property string queryId: ""
    property string writeId: ""
    property string writeMethod: ""
    property int currentPage: 1
    property int requestedPage: 1
    property int totalPages: 0
    property var selectedCopy: ({})
    property string queryError: ""
    property string feedback: ""
    property string retireError: ""
    property bool changed: false
    readonly property bool loading: queryId !== ""
    readonly property bool saving: writeId !== ""
    readonly property bool busy: loading || saving
    readonly property bool hasSelection: selectedCopy.id !== undefined

    ListModel { id: copyModel }

    function openForBook(id, name) {
        bookId = id
        bookTitle = name
        changed = false
        feedback = ""
        open()
        loadCopies(1)
    }

    function loadCopies(pageNumber) {
        if (busy) return
        requestedPage = pageNumber
        selectedCopy = ({})
        barcodeInput.clear()
        queryError = ""
        copyModel.clear()
        queryId = ApiClient.request("GET", "/api/v1/books/" + bookId + "/copies",
                                    { page: pageNumber, page_size: 20 }, null, true)
    }

    function validId(value) {
        return typeof value === "string" && /^[1-9][0-9]*$/.test(value)
    }

    function errorText(result) {
        if (result.status === 404 || result.status === 405) return "接口或资源待联调（HTTP " + result.status + "）"
        if (result.status === 401) return "请先使用管理员账号登录"
        if (result.status === 403) return "当前账号没有馆藏管理权限"
        if (result.code === "DUPLICATE_RESOURCE") return "副本条码重复"
        if (result.body && result.body.detail) return String(result.body.detail)
        return result.message || "请求失败，请检查服务器"
    }

    // 只发送契约允许的 barcode，不直接修改副本借阅状态
    function saveCopy(edit) {
        if (busy) return
        if (edit && (!hasSelection || selectedCopy.status === "retired")) return
        let barcode = barcodeInput.text.trim()
        if (barcode === "") {
            feedback = "请输入副本条码"
            return
        }
        if (edit) {
            sendWrite("PATCH", "/api/v1/copies/" + selectedCopy.id, { barcode: barcode })
        } else {
            sendWrite("POST", "/api/v1/books/" + bookId + "/copies", { barcode: barcode })
        }
    }

    function sendWrite(method, path, body) {
        if (busy) return
        feedback = ""
        retireError = ""
        writeMethod = method
        writeId = ApiClient.request(method, path, {}, body, true)
    }

    function showCopies(body) {
        if (!body || !body.data || typeof body.data === "string" || !Number.isInteger(body.data.length) || !body.meta ||
            !Number.isInteger(body.meta.page) || body.meta.page < 1 ||
            !Number.isInteger(body.meta.total_pages) || body.meta.total_pages < 0) {
            queryError = "副本列表或分页响应格式错误"
            return
        }
        for (let copy of body.data) {
            if (!copy || !validId(copy.id) || copy.book_id !== bookId || typeof copy.barcode !== "string" ||
                ["available", "borrowed", "retired"].indexOf(copy.status) === -1) {
                queryError = "馆藏副本字段与接口契约不一致"
                return
            }
        }
        for (let copy of body.data) {
            copyModel.append({ copyId: copy.id, barcode: copy.barcode, copyStatus: copy.status })
        }
        currentPage = body.meta.page
        totalPages = body.meta.total_pages
    }

    function statusText(status) {
        if (status === "available") return "可借"
        if (status === "borrowed") return "已借出"
        return "已退藏"
    }

    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (dialog.queryId !== "" && id === dialog.queryId) {
                dialog.queryId = ""
                if (!result.ok || result.status !== 200) {
                    dialog.queryError = dialog.errorText(result)
                    return
                }
                dialog.showCopies(result.body)
                return
            }
            if (dialog.writeId === "" || id !== dialog.writeId) return
            dialog.writeId = ""
            let expected = 200
            if (dialog.writeMethod === "POST") expected = 201
            if (dialog.writeMethod === "DELETE") expected = 204
            if (!result.ok || result.status !== expected) {
                dialog.feedback = dialog.errorText(result)
                if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500) {
                    dialog.changed = true
                    dialog.feedback += "；写入结果未确认，请刷新核对后再试。"
                }
                dialog.retireError = dialog.feedback
                return
            }
            dialog.changed = true
            dialog.feedback = "操作成功，正在刷新副本列表"
            retireDialog.close()
            dialog.loadCopies(1)
        }
    }

    contentItem: ColumnLayout {
        spacing: 8
        Label { Layout.fillWidth: true; text: "每个条码代表一册实体图书。借阅状态由后端借还事务维护。"; wrapMode: Text.Wrap }
        RowLayout {
            Layout.fillWidth: true
            enabled: !dialog.busy
            AdminField { id: barcodeInput; Layout.fillWidth: true; maximumLength: 64; placeholderText: "输入唯一馆藏条码" }
            AdminButton { primaryAction: true; text: "新增副本"; onClicked: dialog.saveCopy(false) }
            AdminButton { text: "修改条码"; enabled: dialog.hasSelection && dialog.selectedCopy.status !== "retired"; onClicked: dialog.saveCopy(true) }
        }
        RowLayout {
            Layout.fillWidth: true
            enabled: !dialog.busy
            AdminButton {
                text: "退藏选中副本"
                enabled: dialog.hasSelection && dialog.selectedCopy.status === "available"
                onClicked: { dialog.retireError = ""; retireDialog.open() }
            }
            AdminButton { text: "刷新"; onClicked: dialog.loadCopies(dialog.currentPage) }
            Label { Layout.fillWidth: true; text: dialog.hasSelection ? "已选：" + dialog.selectedCopy.barcode : "点击副本行选择"; elide: Text.ElideRight }
        }
        Label { Layout.fillWidth: true; text: dialog.feedback; visible: text !== ""; wrapMode: Text.Wrap }
        BusyIndicator { running: dialog.busy; visible: running; Layout.alignment: Qt.AlignHCenter }
        Label { Layout.fillWidth: true; text: dialog.queryError; visible: text !== ""; color: "#b3261e"; wrapMode: Text.Wrap }
        AdminButton { text: "重试查询"; visible: dialog.queryError !== ""; enabled: !dialog.busy; onClicked: dialog.loadCopies(dialog.requestedPage) }
        Label { text: "暂无馆藏副本"; visible: !dialog.loading && dialog.queryError === "" && copyModel.count === 0 }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 3
            model: copyModel
            visible: !dialog.loading && dialog.queryError === ""
            delegate: Rectangle {
                id: copyRow
                required property string copyId
                required property string barcode
                required property string copyStatus
                width: ListView.view.width
                height: 46
                radius: 6
                color: dialog.selectedCopy.id === copyId ? "#e8f3ff" : "#f5f7fa"
                border.color: dialog.selectedCopy.id === copyId ? "#409eff" : "#ebeef5"
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    Label { text: copyRow.barcode; Layout.fillWidth: true; elide: Text.ElideRight }
                    Label { text: dialog.statusText(copyRow.copyStatus) }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !dialog.busy
                    onClicked: {
                        dialog.selectedCopy = { id: copyRow.copyId, barcode: copyRow.barcode, status: copyRow.copyStatus }
                        barcodeInput.text = copyRow.barcode
                    }
                }
            }
            ScrollBar.vertical: ScrollBar {}
        }
        RowLayout {
            enabled: !dialog.busy && dialog.queryError === ""
            AdminButton { text: "上一页"; enabled: dialog.currentPage > 1; onClicked: dialog.loadCopies(dialog.currentPage - 1) }
            Label { text: dialog.totalPages === 0 ? "0 / 0" : dialog.currentPage + " / " + dialog.totalPages }
            AdminButton { text: "下一页"; enabled: dialog.currentPage < dialog.totalPages; onClicked: dialog.loadCopies(dialog.currentPage + 1) }
        }
    }
    footer: DialogButtonBox {
        alignment: Qt.AlignRight
        padding: 12
        background: Rectangle { color: "transparent" }
        AdminButton { text: "关闭"; enabled: !dialog.busy; onClicked: dialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
    }

    // 退藏前确认；借出状态不允许直接退藏
    AdminDialog {
        id: retireDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(430, parent.width - 30)
        title: "确认退藏"
        modal: true
        closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "确认退藏副本 " + (dialog.selectedCopy.barcode ?? "") + "？历史记录仍保留。" }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: dialog.retireError; color: "#b3261e"; visible: text !== "" }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !dialog.saving; onClicked: retireDialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton {
                text: "确认退藏"
                dangerAction: true
                enabled: !dialog.saving && dialog.hasSelection && dialog.selectedCopy.status === "available"
                onClicked: dialog.sendWrite("DELETE", "/api/v1/copies/" + dialog.selectedCopy.id, null)
                DialogButtonBox.buttonRole: DialogButtonBox.ActionRole
            }
        }
    }
}
