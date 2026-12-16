pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0
import "AdminValidation.js" as Validation

AdminDialog {
    id: dialog
    title: "馆藏管理 · " + bookTitle
    width: Math.min(860, parent.width - 30)
    height: Math.min(560, parent.height - 30)
    closePolicy: Popup.NoAutoClose
    property string bookId: ""
    property string bookTitle: ""
    property var copies: []
    property var targetCopy: null
    property bool editing: false
    property string writeId: ""
    property string writeMethod: ""
    property string submittedBarcode: ""
    property string confirmedCopyId: ""
    property string queryError: ""
    property string formError: ""
    property string feedback: ""
    property bool success: false
    property string pendingSuccess: ""
    property bool changed: false
    property int currentPage: 1
    readonly property int totalPages: Math.ceil(copies.length / 20)
    readonly property bool loading: copyQuery.loading
    readonly property bool saving: writeId !== ""
    readonly property bool busy: loading || saving
    readonly property var activeCopies: copies.filter(c => c.status !== "retired")
    readonly property var availableCopies: copies.filter(c => c.status === "available")
    function openForBook(id, name) {
        bookId = id; bookTitle = name; changed = false; feedback = ""; pendingSuccess = ""; copies = []; currentPage = 1
        open(); loadCopies()
    }
    function loadCopies() {
        if (busy) return
        queryError = ""
        copyQuery.start("/api/v1/books/" + bookId + "/copies", {})
    }
    function showError(message) { success = false; feedback = message }
    AdminPagedQuery {
        id: copyQuery
        onCompleted: function(rows) {
            for (let c of rows) {
                if (Validation.normalizeId(c.book_id) !== dialog.bookId || typeof c.barcode !== "string" || ["available","borrowed","retired"].indexOf(c.status) < 0) {
                    dialog.queryError = "馆藏资料不完整，请刷新"; dialog.finishRefresh(false); return
                }
            }
            dialog.copies = rows
            dialog.currentPage = Math.max(1, Math.min(dialog.currentPage, dialog.totalPages))
            // 写入成功后，从重新读到的列表中核对这册书。
            if (dialog.pendingSuccess !== "") {
                let latest = rows.find(c => Validation.normalizeId(c.id) === dialog.confirmedCopyId)
                let verified = dialog.writeMethod === "DELETE" ? (!latest || latest.status === "retired") : (latest && latest.barcode === dialog.submittedBarcode)
                if (!verified) {
                    dialog.pendingSuccess = ""
                    dialog.showError("操作已收到成功响应，但最新馆藏未显示预期变更，请核对")
                }
            }
            dialog.finishRefresh(true)
        }
        onFailed: function(message) { dialog.queryError = message; dialog.finishRefresh(false) }
    }
    function finishRefresh(ok) {
        if (pendingSuccess !== "") {
            success = ok
            feedback = pendingSuccess + (ok ? "" : "；列表更新失败，请刷新")
            pendingSuccess = ""
        }
    }
    function openEditor(copy) {
        if (busy || queryError !== "") return
        targetCopy = copy; editing = copy !== null; formError = ""
        barcodeInput.text = editing ? copy.barcode : ""
        editor.open(); barcodeInput.forceActiveFocus(); barcodeInput.selectAll()
    }
    function submit() {
        let value = barcodeInput.text.trim()
        if (busy || value === "" || (editing && value === targetCopy.barcode)) return
        if (copies.some(c => c.barcode === value && (!editing || Validation.normalizeId(c.id) !== Validation.normalizeId(targetCopy.id)))) { formError = "该馆藏编号已存在"; return }
        submittedBarcode = value
        writeMethod = editing ? "PATCH" : "POST"
        formError = ""
        writeId = ApiClient.request(writeMethod, editing ? "/api/v1/copies/" + targetCopy.id : "/api/v1/books/" + bookId + "/copies", {}, {barcode: value}, true)
    }
    function removeCopy(copy) { targetCopy = copy; formError = ""; retireDialog.open() }
    function submitRemove() {
        if (busy || !targetCopy || targetCopy.status !== "available") return
        writeMethod = "DELETE"; formError = ""
        writeId = ApiClient.request("DELETE", "/api/v1/copies/" + targetCopy.id, {}, null, true)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (dialog.writeId === "" || id !== dialog.writeId) return
            dialog.writeId = ""
            let expected = dialog.writeMethod === "POST" ? 201 : dialog.writeMethod === "PATCH" ? 200 : 204
            if (!result.ok || result.status !== expected) {
                dialog.formError = result.code === "DUPLICATE_RESOURCE" ? "该馆藏编号已存在" : result.code === "RESOURCE_IN_USE" ? "该册图书尚未归还，无法移除" : copyQuery.errorText(result)
                if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || (result.status >= 200 && result.status < 300)) {
                    dialog.changed = true; editor.close(); retireDialog.close(); dialog.showError("操作结果未确认，请核对最新馆藏后再操作"); dialog.loadCopies()
                }
                return
            }
            let row = result.body ? result.body.data : null
            if (dialog.writeMethod !== "DELETE" && (!row || Validation.normalizeId(row.id) === "" || Validation.normalizeId(row.book_id) !== dialog.bookId || row.barcode !== dialog.submittedBarcode || (dialog.writeMethod === "PATCH" && Validation.normalizeId(row.id) !== Validation.normalizeId(dialog.targetCopy.id)))) {
                dialog.changed = true; editor.close(); dialog.showError("服务器返回的编号与提交内容不一致，请核对最新馆藏"); dialog.loadCopies(); return
            }
            dialog.changed = true
            dialog.confirmedCopyId = dialog.writeMethod === "DELETE" ? Validation.normalizeId(dialog.targetCopy.id) : Validation.normalizeId(row.id)
            dialog.pendingSuccess = dialog.writeMethod === "PATCH" ? "馆藏编号修改成功" : dialog.writeMethod === "POST" ? "馆藏新增成功" : "馆藏已移除"
            editor.close(); retireDialog.close(); dialog.loadCopies()
        }
    }
    contentItem: ColumnLayout {
        spacing: 10
        Label { Layout.fillWidth: true; text: dialog.loading || dialog.queryError !== "" ? "馆藏数量暂未确认" : "馆藏总量：" + dialog.activeCopies.length + " 册     可借：" + dialog.availableCopies.length + " 册     已借出：" + (dialog.activeCopies.length - dialog.availableCopies.length) + " 册"; wrapMode: Text.Wrap }
        RowLayout {
            Item { Layout.fillWidth: true }
            AdminButton { text: "＋ 新增馆藏"; primaryAction: true; enabled: !dialog.busy && dialog.queryError === ""; onClicked: dialog.openEditor(null) }
            AdminButton { text: "刷新"; enabled: !dialog.busy; onClicked: dialog.loadCopies() }
        }
        AdminNotice { Layout.fillWidth: true; message: dialog.feedback; success: dialog.success; onDismissed: dialog.feedback = "" }
        Label { text: "正在加载馆藏…"; visible: dialog.loading }
        Label { Layout.fillWidth: true; text: dialog.queryError; color: "#c45656"; visible: text !== ""; wrapMode: Text.Wrap }
        Flickable {
            id: copiesTable
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: Math.max(width, 540); contentHeight: height
            readonly property int leftInset: 10
            readonly property int rightInset: 18
            readonly property int columnGap: 10
            readonly property int stateWidth: 100
            readonly property int actionWidth: 210
            readonly property int codeWidth: Math.floor(contentWidth - leftInset - rightInset - 2 * columnGap - stateWidth - actionWidth)
            ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
            ColumnLayout {
                width: copiesTable.contentWidth
                height: Math.max(0, copiesTable.height - (copiesTable.contentWidth > copiesTable.width ? 14 : 0))
                spacing: 4
                Item {
                    Layout.fillWidth: true; Layout.preferredHeight: 32
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: copiesTable.leftInset; anchors.rightMargin: copiesTable.rightInset
                        spacing: copiesTable.columnGap
                        AdminTableLabel {
                            columnWidth: copiesTable.codeWidth
                            text: "馆藏编号"
                            font.bold: true
                            horizontalAlignment: Text.AlignLeft
                        }
                        AdminTableLabel {
                            columnWidth: copiesTable.stateWidth
                            text: "状态"
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                        }
                        AdminTableLabel {
                            columnWidth: copiesTable.actionWidth
                            text: "操作"
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4
                    model: dialog.copies.slice((dialog.currentPage - 1) * 20, dialog.currentPage * 20)
                    visible: !dialog.loading && dialog.queryError === ""
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        width: ListView.view.width; height: 58; radius: 6; color: "#f5f7fa"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: copiesTable.leftInset; anchors.rightMargin: copiesTable.rightInset
                            anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: copiesTable.columnGap
                            AdminTableLabel {
                                columnWidth: copiesTable.codeWidth
                                text: row.modelData.barcode
                                horizontalAlignment: Text.AlignLeft
                                textFormat: Text.PlainText
                            }
                            AdminTableLabel {
                                columnWidth: copiesTable.stateWidth
                                text: row.modelData.status === "available" ? "可借阅" : row.modelData.status === "borrowed" ? "已借出" : "已移除"
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                color: row.modelData.status === "available" ? "#27834b" : "#606266"
                            }
                            Item { Layout.minimumWidth: copiesTable.actionWidth; Layout.preferredWidth: copiesTable.actionWidth; Layout.maximumWidth: copiesTable.actionWidth; Layout.fillHeight: true
                                RowLayout { anchors.centerIn: parent; spacing: 6
                                    AdminButton { text: "修改编号"; enabled: !dialog.busy && row.modelData.status !== "retired"; onClicked: dialog.openEditor(row.modelData) }
                                    AdminButton { text: "移除"; dangerAction: true; enabled: !dialog.busy && row.modelData.status === "available"; onClicked: dialog.removeCopy(row.modelData) }
                                }
                            }
                        }
                    }
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                }
            }
        }
        Label { text: "暂无馆藏"; visible: !dialog.loading && dialog.queryError === "" && dialog.copies.length === 0 }
        AdminPagination {
            enabled: !dialog.busy && dialog.queryError === ""
            currentPage: dialog.currentPage
            totalPages: dialog.totalPages
            onPageRequested: function(pageNumber) { dialog.currentPage = pageNumber }
        }
    }
    footer: DialogButtonBox {
        alignment: Qt.AlignRight
        padding: 12
        background: Rectangle { color: "transparent" }
        AdminButton { text: "关闭"; enabled: !dialog.busy; onClicked: dialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
    }
    AdminDialog {
        id: editor
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(470, parent.width - 30)
        title: dialog.editing ? "修改馆藏编号" : "新增馆藏"
        closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; text: dialog.editing ? "请输入新的馆藏编号，借阅历史不受影响。" : "为这本书添加一册实体图书。"; wrapMode: Text.Wrap }
            AdminField { id: barcodeInput; Layout.fillWidth: true; maximumLength: 64; placeholderText: "请输入或扫描馆藏编号"; enabled: !dialog.saving }
            Label { Layout.fillWidth: true; visible: dialog.formError !== ""; text: dialog.formError; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !dialog.saving; onClicked: editor.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: dialog.saving ? "保存中…" : "保存"; primaryAction: true; enabled: !dialog.busy && barcodeInput.text.trim() !== "" && (!dialog.editing || (dialog.targetCopy && barcodeInput.text.trim() !== dialog.targetCopy.barcode)); onClicked: dialog.submit(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
    AdminDialog {
        id: retireDialog
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(460, parent.width - 30)
        title: "移除馆藏"; closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: "确定移除馆藏“" + (dialog.targetCopy ? dialog.targetCopy.barcode : "") + "”？\n移除后该册图书不再提供借阅，历史记录仍会保留。" }
            Label { Layout.fillWidth: true; text: dialog.formError; visible: text !== ""; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !dialog.saving; onClicked: retireDialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: dialog.saving ? "处理中…" : "确认移除"; dangerAction: true; enabled: !dialog.busy; onClicked: dialog.submitRemove(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
}
