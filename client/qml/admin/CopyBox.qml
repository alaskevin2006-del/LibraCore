pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import LibraCore.Network 1.0

AdminDialog {
    id: dialog
    title: "馆藏管理 · " + book_title
    width: Math.min(860, parent.width - 30)
    height: Math.min(560, parent.height - 30)
    closePolicy: Popup.NoAutoClose
    property string book_id: ""
    property string book_title: ""
    property var copies: []
    property var now_copy: null
    property bool editing: false
    property string save_request: ""
    property string save_way: ""
    property string save_code: ""
    property string load_error: ""
    property string form_error: ""
    property string feedback: ""
    property bool success: false
    property string save_tip: ""
    property bool changed: false
    readonly property bool loading: copy_query.loading
    readonly property bool saving: save_request !== ""
    readonly property bool busy: loading || saving
    readonly property var used_copies: copies.filter(copy => copy.status !== "retired")
    readonly property var free_copies: copies.filter(copy => copy.status === "available")
    function load_copies() {
        if (busy) return
        load_error = ""
        copy_query.start("/api/v1/books/" + book_id + "/copies")
    }
    function open_book(id, name) {
        book_id = id
        book_title = name
        changed = false
        feedback = ""
        save_tip = ""
        copies = []
        open()
        load_copies()
    }
    function show_error(message) { success = false; feedback = message }
    function after_reload(ok) {
        if (save_tip !== "") {
            success = ok
            feedback = save_tip + (ok ? "" : "；列表更新失败，请刷新")
            save_tip = ""
        }
    }
    function open_form(copy) {
        if (busy || load_error !== "") return
        now_copy = copy; editing = copy !== null; form_error = ""
        code_input.text = editing ? copy.barcode : ""
        editor.open(); code_input.forceActiveFocus(); code_input.selectAll()
    }
    function submit() {
        if (busy) return
        const value = code_input.text.trim()
        if (value === "" || (editing && value === now_copy.barcode)) return
        if (copies.some(copy => copy.barcode === value && (!editing || String(copy.id) !== String(now_copy.id)))) { form_error = "该馆藏编号已存在"; return }
        save_code = value
        save_way = editing ? "PATCH" : "POST"
        form_error = ""
        save_request = ApiClient.request(save_way, editing ? "/api/v1/copies/" + now_copy.id : "/api/v1/books/" + book_id + "/copies", {}, {barcode: value}, true)
    }
    function remove_copy(copy) { now_copy = copy; form_error = ""; remove_box.open() }
    function save_remove() {
        if (busy || !now_copy || now_copy.status !== "available") return
        save_way = "DELETE"; form_error = ""
        save_request = ApiClient.request("DELETE", "/api/v1/copies/" + now_copy.id, {}, null, true)
    }
    PageQuery {
        id: copy_query
        onCompleted: function(rows) {
            dialog.copies = rows
            dialog.after_reload(true)
        }
        onFailed: function(message) { dialog.load_error = message; dialog.after_reload(false) }
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (dialog.save_request === "" || id !== dialog.save_request) return
            dialog.save_request = ""
            let expected = dialog.save_way === "POST" ? 201 : dialog.save_way === "PATCH" ? 200 : 204
            if (!result.ok || result.status !== expected) {
                dialog.form_error = result.code === "DUPLICATE_RESOURCE" ? "该馆藏编号已存在" : result.code === "RESOURCE_IN_USE" ? "该册图书尚未归还，无法移除" : copy_query.error_text(result)
                if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || (result.status >= 200 && result.status < 300)) {
                    dialog.changed = true; editor.close(); remove_box.close()
                    if (result.errorKind === "network")
                        dialog.show_error("网络连接异常，请在网络恢复后刷新馆藏，确认操作是否成功。")
                    else
                        dialog.show_error("操作结果未确认，请核对最新馆藏后再操作")
                    dialog.load_copies()
                }
                return
            }
            let row = result.body ? result.body.data : null
            if (dialog.save_way !== "DELETE" && (!row || !row.id || String(row.book_id) !== dialog.book_id || row.barcode !== dialog.save_code || (dialog.save_way === "PATCH" && String(row.id) !== String(dialog.now_copy.id)))) {
                dialog.changed = true; editor.close(); dialog.show_error("服务器返回的编号与提交内容不一致，请核对最新馆藏"); dialog.load_copies(); return
            }
            dialog.changed = true
            dialog.save_tip = dialog.save_way === "PATCH" ? "馆藏编号修改成功" : dialog.save_way === "POST" ? "馆藏新增成功" : "馆藏已移除"
            editor.close(); remove_box.close(); dialog.load_copies()
        }
    }
    contentItem: ColumnLayout {
        spacing: 10
        Label { Layout.fillWidth: true; text: dialog.loading || dialog.load_error !== "" ? "馆藏数量暂未确认" : "馆藏总量：" + dialog.used_copies.length + " 册     可借：" + dialog.free_copies.length + " 册     已借出：" + (dialog.used_copies.length - dialog.free_copies.length) + " 册"; wrapMode: Text.Wrap }
        RowLayout {
            Item { Layout.fillWidth: true }
            AdminButton { text: "新增馆藏"; enabled: !dialog.busy && dialog.load_error === ""; onClicked: dialog.open_form(null) }
            AdminButton { text: "刷新"; enabled: !dialog.busy; onClicked: dialog.load_copies() }
        }
        Tips { Layout.fillWidth: true; message: dialog.feedback; success: dialog.success; onDismissed: dialog.feedback = "" }
        Label { text: "正在加载馆藏…"; visible: dialog.loading }
        Label { Layout.fillWidth: true; text: dialog.load_error; color: "#c45656"; visible: text !== ""; wrapMode: Text.Wrap }
        Flickable {
            id: copy_table
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true; flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: Math.max(width, 540); contentHeight: height
            readonly property int left_gap: 10
            readonly property int right_gap: 18
            readonly property int column_gap: 10
            readonly property int state_width: 100
            readonly property int button_width: 210
            readonly property int code_width: Math.floor(contentWidth - left_gap - right_gap - 2 * column_gap - state_width - button_width)
            ScrollBar.horizontal: Basic.ScrollBar { policy: ScrollBar.AsNeeded }
            ColumnLayout {
                width: copy_table.contentWidth
                height: Math.max(0, copy_table.height - (copy_table.contentWidth > copy_table.width ? 14 : 0))
                spacing: 4
                Item {
                    Layout.fillWidth: true; Layout.preferredHeight: 32
                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: copy_table.left_gap; anchors.rightMargin: copy_table.right_gap
                        spacing: copy_table.column_gap
                        TableText {
                            column_width: copy_table.code_width
                            text: "馆藏编号"
                            font.bold: true
                            horizontalAlignment: Text.AlignLeft
                        }
                        TableText {
                            column_width: copy_table.state_width
                            text: "状态"
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                        }
                        TableText {
                            column_width: copy_table.button_width
                            text: "操作"
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
                ListView {
                    Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4
                    model: dialog.copies
                    visible: !dialog.loading && dialog.load_error === ""
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        width: ListView.view.width; height: 58; radius: 8; color: "#eef3eb"
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: copy_table.left_gap; anchors.rightMargin: copy_table.right_gap
                            anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: copy_table.column_gap
                            TableText {
                                column_width: copy_table.code_width
                                text: row.modelData.barcode
                                horizontalAlignment: Text.AlignLeft
                                textFormat: Text.PlainText
                            }
                            TableText {
                                column_width: copy_table.state_width
                                text: row.modelData.status === "available" ? "可借阅" : row.modelData.status === "borrowed" ? "已借出" : "已移除"
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                color: row.modelData.status === "available" ? "#305e4d" : "#536b60"
                            }
                            Item { Layout.minimumWidth: copy_table.button_width; Layout.preferredWidth: copy_table.button_width; Layout.maximumWidth: copy_table.button_width; Layout.fillHeight: true
                                RowLayout { anchors.centerIn: parent; spacing: 6
                                    AdminButton { text: "修改编号"; enabled: !dialog.busy && row.modelData.status !== "retired"; onClicked: dialog.open_form(row.modelData) }
                                    AdminButton { text: "移除"; enabled: !dialog.busy && row.modelData.status === "available"; onClicked: dialog.remove_copy(row.modelData) }
                                }
                            }
                        }
                    }
                    ScrollBar.vertical: Basic.ScrollBar { policy: ScrollBar.AsNeeded }
                }
            }
        }
        Label { text: "暂无馆藏"; visible: !dialog.loading && dialog.load_error === "" && dialog.copies.length === 0 }
        Label {
            Layout.fillWidth: true
            text: dialog.loading || dialog.load_error !== "" ? "未取得总数" : "共 " + dialog.copies.length + " 条馆藏记录"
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
            AdminField { id: code_input; Layout.fillWidth: true; maximumLength: 64; placeholderText: "请输入馆藏编号"; enabled: !dialog.saving }
            Label { Layout.fillWidth: true; visible: dialog.form_error !== ""; text: dialog.form_error; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !dialog.saving; onClicked: editor.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: dialog.saving ? "保存中…" : "保存"; enabled: !dialog.busy && code_input.text.trim() !== "" && (!dialog.editing || (dialog.now_copy && code_input.text.trim() !== dialog.now_copy.barcode)); onClicked: dialog.submit(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
    AdminDialog {
        id: remove_box
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(460, parent.width - 30)
        title: "移除馆藏"; closePolicy: Popup.NoAutoClose
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: "确定移除馆藏“" + (dialog.now_copy ? dialog.now_copy.barcode : "") + "”？\n移除后该册图书不再提供借阅，历史记录仍会保留。" }
            Label { Layout.fillWidth: true; text: dialog.form_error; visible: text !== ""; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !dialog.saving; onClicked: remove_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: dialog.saving ? "处理中…" : "确认移除"; enabled: !dialog.busy; onClicked: dialog.save_remove(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
}
