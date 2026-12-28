pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page
    property var readers: []
    property var now_reader: null
    property bool editing: false
    property bool change_status: false
    property string load_error: ""
    property string form_error: ""
    property string feedback: ""
    property string save_tip: ""
    property bool success: false
    property string save_request: ""
    property string save_way: ""
    property bool password_reset: false
    property string keyword: ""
    property bool ready: false
    readonly property bool loading: reader_query.loading
    readonly property bool saving: save_request !== ""
    readonly property bool busy: loading || saving
    readonly property var show_readers: readers.filter(function(reader) {
        let match = (reader.display_name + " " + reader.username).toLowerCase().indexOf(page.keyword.toLowerCase()) >= 0
        return match && (state_box.currentIndex === 0 || reader.is_active === (state_box.currentIndex === 1))
    })
    // 只筛选手头的读者名单，搜索时不用再发请求。
    function find_readers(input) {
        if (busy) return
        keyword = input
        reader_list.positionViewAtBeginning()
    }
    function load_readers() {
        if (busy) return
        load_error = ""; ready = false
        reader_query.start("/api/v1/readers")
    }
    function show_time(value) {
        if (!value) return "未提供"
        const date = new Date(value)
        if (isNaN(date.getTime())) return String(value)
        return Qt.formatDateTime(date, "yyyy-MM-dd HH:mm")
    }
    function after_reload(ok) {
        if (save_tip !== "") { success = ok; feedback = save_tip + (ok ? "" : "；列表更新失败，请刷新"); save_tip = "" }
    }
    function open_form(row) {
        if (busy || !ready) return
        now_reader = row; editing = row !== null; form_error = ""
        password_reset = false
        username_input.text = editing ? row.username : ""
        name_input.text = editing ? row.display_name : ""
        email_input.text = editing ? row.email || "" : ""
        password_input.text = ""; editor.open()
    }
    function send_save(method, body) {
        if (busy) return
        save_way = method; form_error = ""; feedback = ""
        change_status = status_box.opened
        save_request = ApiClient.request(method, method === "POST" ? "/api/v1/readers" : "/api/v1/readers/" + now_reader.id, {}, body, true)
    }
    function save_reader() {
        if (busy) return
        const name = name_input.text.trim()
        if (!name || (!editing && !username_input.text.trim())) {
            form_error = "请填写读者姓名和账号"
            return
        }
        if (!editing && password_input.text.length < 8) {
            form_error = "初始密码至少 8 个字符"
            return
        }
        const email = email_input.text.trim()
        if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
            form_error = "请输入有效邮箱，或留空"
            return
        }

        if (editing) {
            const body = {}
            if (name !== now_reader.display_name)
                body.display_name = name
            if (email !== (now_reader.email || ""))
                body.email = email || null
            if (!Object.keys(body).length) {
                form_error = "没有修改内容"
                return
            }
            send_save("PATCH", body)
            return
        }

        send_save("POST", {
            username: username_input.text.trim(),
            password: password_input.text,
            display_name: name,
            email: email || null
        })
    }
    function reset_password() {
        if (busy) return
        let password = new_password_input.text
        if (password.trim() === "") {
            reset_box.error_message = "请输入新密码"
            return
        }
        if (password.length < 8) {
            reset_box.error_message = "密码至少 8 个字符"
            return
        }
        if (password !== confirm_password_input.text) {
            reset_box.error_message = "两次输入的密码不一致"
            return
        }
        reset_box.error_message = ""
        save_way = "reset"
        let path = "/api/v1/readers/" + now_reader.id + "/password/reset"
        save_request = ApiClient.request("POST", path, {}, { new_password: password }, true)
    }

    function open_status(row) {
        if (busy || !ready) return
        now_reader = row
        form_error = ""
        status_box.open()
    }
    PageQuery {
        id: reader_query
        onCompleted: function(rows) {
            page.readers = rows; page.ready = true
            page.after_reload(true)
        }
        onFailed: function(message) { page.load_error = message; page.after_reload(false) }
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.save_request === "" || id !== page.save_request) return
            page.save_request = ""
            if (page.save_way === "reset") {
                if (result.ok && result.status === 204) {
                    reset_box.close()
                    page.password_reset = true
                } else if (result.errorKind === "network") {
                    reset_box.error_message = "网络连接异常，无法确认密码是否已重置。请在网络恢复后重试。"
                } else {
                    reset_box.error_message = reader_query.error_text(result)
                }
                return
            }
            let expected = page.save_way === "POST" ? 201 : page.save_way === "DELETE" ? 204 : 200
            if (!result.ok || result.status !== expected) {
                page.form_error = result.code === "RESOURCE_IN_USE" ? "该读者还有未归还图书，请先办理归还" : result.code === "DUPLICATE_RESOURCE" ? "账号已存在" : reader_query.error_text(result)
                if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || (result.status >= 200 && result.status < 300)) {
                    editor.close(); status_box.close(); page.success = false
                    page.feedback = "操作结果未确认，请核对最新资料"
                    if (result.errorKind === "network")
                        page.feedback = "网络连接异常，请在网络恢复后刷新读者列表，确认操作是否成功。"
                    page.load_readers()
                }
                return
            }
            let row = result.body ? result.body.data : null
            if (page.save_way !== "DELETE" && (!row || !row.id
                    || (page.save_way === "PATCH" && String(row.id) !== String(page.now_reader.id)))) {
                editor.close(); status_box.close(); page.success = false; page.feedback = "服务器返回的资料未能确认修改，请核对最新记录"; page.load_readers(); return
            }
            page.save_tip = page.save_way === "DELETE" ? "账号已停用" : page.change_status ? "账号已恢复" : page.save_way === "POST" ? "读者新增成功" : "资料修改成功"
            editor.close(); status_box.close(); page.load_readers()
        }
    }
    Component.onCompleted: load_readers()
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 20; spacing: 10
        Label {
            text: "读者管理"; font.family: "SimSun"; font.pixelSize: 27; font.bold: true
            Layout.fillWidth: true
            Layout.minimumHeight: 36; Layout.preferredHeight: 36; Layout.maximumHeight: 36
            verticalAlignment: Text.AlignVCenter
        }
        RowLayout {
            Layout.fillWidth: true; enabled: !page.busy
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            FindBar {
                id: reader_find
                Layout.fillWidth: true; Layout.fillHeight: true
                placeholderText: "搜索读者姓名或账号"
                onSearchRequested: function(keyword) { page.find_readers(keyword) }

                ComboBox {
                    id: state_box; model: ["全部状态","正常","已停用"]
                    Layout.preferredWidth: 140; Layout.fillHeight: true
                    onActivated: reader_list.positionViewAtBeginning()
                }
            }
            AdminButton {
                text: "重置"
                Layout.fillHeight: true
                onClicked: {
                    reader_find.keyword = ""
                    state_box.currentIndex = 0
                    reader_find.submitSearch()
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            spacing: 8
            AdminButton { text: "新增读者"; Layout.fillHeight: true; enabled: page.ready && !page.busy; onClicked: page.open_form(null) }
            AdminButton { text: "刷新"; Layout.fillHeight: true; enabled: !page.busy; onClicked: page.load_readers() }
            Item { Layout.fillWidth: true }
        }
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            Flickable {
                id: reader_table
                anchors.fill: parent
                clip: true; flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: Math.max(width, 900); contentHeight: height
                readonly property int left_gap: 10
                readonly property int right_gap: 18
                readonly property int column_gap: 10
                readonly property int state_width: 90
                readonly property int button_width: 190
                readonly property int free_width: Math.floor(contentWidth - left_gap - right_gap - 5 * column_gap - state_width - button_width)
                readonly property int time_width: 150
                readonly property int name_width: Math.floor((free_width - time_width) * 0.24)
                readonly property int account_width: Math.floor((free_width - time_width) * 0.30)
                readonly property int email_width: free_width - time_width - name_width - account_width
                ScrollBar.horizontal: Basic.ScrollBar { policy: ScrollBar.AsNeeded }
                ColumnLayout {
                    width: reader_table.contentWidth
                    height: Math.max(0, reader_table.height - (reader_table.contentWidth > reader_table.width ? 14 : 0))
                    spacing: 4
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: reader_table.left_gap; anchors.rightMargin: reader_table.right_gap
                            spacing: reader_table.column_gap
                            TableText {
                                column_width: reader_table.name_width
                                text: "姓名"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            TableText {
                                column_width: reader_table.account_width
                                text: "账号"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            TableText {
                                column_width: reader_table.email_width
                                text: "邮箱"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            TableText {
                                column_width: reader_table.time_width
                                text: "开户时间"
                                font.bold: true
                                horizontalAlignment: Text.AlignLeft
                            }
                            TableText {
                                column_width: reader_table.state_width
                                text: "状态"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                            TableText {
                                column_width: reader_table.button_width
                                text: "操作"
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                    ListView {
                        id: reader_list
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4
                        model: page.ready ? page.show_readers : []
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: ListView.view.width; height: 76; radius: 8; color: "#eef3eb"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: reader_table.left_gap; anchors.rightMargin: reader_table.right_gap
                                anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: reader_table.column_gap
                                TableText {
                                    column_width: reader_table.name_width
                                    text: row.modelData.display_name
                                    textFormat: Text.PlainText
                                    color: "#203f36"
                                    font.bold: true
                                }
                                TableText {
                                    column_width: reader_table.account_width
                                    text: row.modelData.username
                                    textFormat: Text.PlainText
                                    color: "#536b60"
                                }
                                TableText {
                                    column_width: reader_table.email_width
                                    text: row.modelData.email || "未填写"
                                    textFormat: Text.PlainText
                                    font.pixelSize: 12
                                }
                                TableText {
                                    column_width: reader_table.time_width
                                    text: page.show_time(row.modelData.created_at)
                                    font.pixelSize: 12
                                }
                                TableText {
                                    column_width: reader_table.state_width
                                    text: row.modelData.is_active ? "正常" : "已停用"
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    color: row.modelData.is_active ? "#305e4d" : "#62736b"
                                }
                                Item { Layout.minimumWidth: reader_table.button_width; Layout.preferredWidth: reader_table.button_width; Layout.maximumWidth: reader_table.button_width; Layout.fillHeight: true
                                    RowLayout { anchors.centerIn: parent; spacing: 6
                                        AdminButton { text: "编辑"; enabled: !page.busy; onClicked: page.open_form(row.modelData) }
                                        AdminButton { text: row.modelData.is_active ? "停用" : "恢复"; enabled: !page.busy; onClicked: page.open_status(row.modelData) }
                                    }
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
                visible: !(page.ready && !page.loading) || text !== ""
                text: page.loading ? "正在加载读者…" : page.load_error !== "" ? page.load_error : page.ready && page.show_readers.length === 0 ? "暂无匹配读者" : ""
                color: page.load_error !== "" ? "#c45656" : "#62736b"
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 64; Layout.preferredHeight: 64; Layout.maximumHeight: 64
            spacing: 12
            Label {
                text: page.ready ? "共 " + page.show_readers.length + " 位读者" : "未取得总数"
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
                }
            }
        }
    }
    AdminDialog {
        id: editor
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(510, parent.width - 30); height: Math.min(480, parent.height - 30)
        title: page.editing ? "编辑读者资料" : "新增读者"; closePolicy: Popup.NoAutoClose
        onClosed: password_input.text = ""
        contentItem: Basic.ScrollView {
            id: form_scroll; clip: true; contentWidth: availableWidth
            ColumnLayout {
                width: form_scroll.availableWidth; enabled: !page.saving
                Label { text: "读者账号 *" }
                AdminField { id: username_input; Layout.fillWidth: true; readOnly: page.editing; maximumLength: 64 }
                Label { text: "初始密码 *（至少 8 字符）"; visible: !page.editing }
                AdminField { id: password_input; Layout.fillWidth: true; visible: !page.editing; echoMode: TextInput.Password }
                Label { text: "读者姓名 *" }
                AdminField { id: name_input; Layout.fillWidth: true; maximumLength: 100 }
                Label { text: "邮箱" }
                AdminField { id: email_input; Layout.fillWidth: true }
                Tips {
                    Layout.fillWidth: true
                    message: page.password_reset ? "密码重置成功" : ""
                    success: true
                    onDismissed: page.password_reset = false
                }
                Label { Layout.fillWidth: true; text: page.form_error; visible: text !== ""; color: "#c45656"; wrapMode: Text.Wrap }
            }
        }
        footer: RowLayout {
            AdminButton {
                Layout.leftMargin: 12
                visible: page.editing
                text: "重置密码"
                enabled: !page.busy
                onClicked: {
                    page.password_reset = false
                    reset_box.open()
                }
            }
            Item { Layout.fillWidth: true }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: editor.close() }
            AdminButton {
                Layout.margins: 8
                text: page.saving && page.save_way !== "reset" ? "保存中…" : "保存"
                enabled: !page.busy
                onClicked: page.save_reader()
            }
        }
    }
    AdminDialog {
        id: reset_box
        property string error_message: ""
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(460, parent.width - 30)
        title: "重置读者密码"
        closePolicy: Popup.NoAutoClose
        onClosed: {
            new_password_input.text = ""
            confirm_password_input.text = ""
            error_message = ""
        }
        contentItem: ColumnLayout {
            enabled: !page.saving
            Label { text: "新密码（至少 8 个字符）" }
            AdminField { id: new_password_input; Layout.fillWidth: true; echoMode: TextInput.Password; maximumLength: 256 }
            Label { text: "确认密码" }
            AdminField { id: confirm_password_input; Layout.fillWidth: true; echoMode: TextInput.Password; maximumLength: 256 }
            Label { Layout.fillWidth: true; text: reset_box.error_message; textFormat: Text.PlainText; visible: text !== ""; color: "#c45656"; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: reset_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: page.saving ? "重置中…" : "确认重置"; enabled: !page.busy; onClicked: page.reset_password(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
    AdminDialog {
        id: status_box
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(460, parent.width - 30); closePolicy: Popup.NoAutoClose
        title: page.now_reader && page.now_reader.is_active ? "确认停用账号" : "确认恢复账号"
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: !page.now_reader ? "" : page.now_reader.is_active ? "停用“" + page.now_reader.display_name + "”的账号？停用后不能登录或借书，历史借阅记录仍会保留。" : "恢复“" + page.now_reader.display_name + "”的账号？恢复后读者可正常登录。" }
            Label { Layout.fillWidth: true; text: page.form_error; color: "#c45656"; visible: text !== ""; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: status_box.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: page.saving ? "处理中…" : "确认"; enabled: !page.busy; onClicked: page.send_save(page.now_reader.is_active ? "DELETE" : "PATCH", page.now_reader.is_active ? null : {is_active:true}); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
}
