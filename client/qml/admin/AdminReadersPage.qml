pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page
    // 兼容旧版 AdminHome 的信号连接；借阅业务统一由借阅管理负责。
    signal loansRequested(string readerId)
    property var readers: []
    property var selectedReader: null
    property bool editing: false
    property bool statusAction: false
    property string queryError: ""
    property string formError: ""
    property string feedback: ""
    property string pendingSuccess: ""
    property bool success: false
    property string writeId: ""
    property string writeMethod: ""
    property var submittedBody: ({})
    property string keyword: ""
    property int currentPage: 1
    property bool ready: false
    readonly property bool loading: readerQuery.loading
    readonly property bool saving: writeId !== ""
    readonly property bool busy: loading || saving
    readonly property var filteredReaders: readers.filter(function(r) {
        let match = (r.display_name + " " + r.username).toLowerCase().indexOf(page.keyword.toLowerCase()) >= 0
        return match && (stateBox.currentIndex === 0 || r.is_active === (stateBox.currentIndex === 1))
    })
    readonly property int totalPages: Math.ceil(filteredReaders.length / 20)
    // 点击搜索或按回车才应用输入内容；搜索不改变服务器数据。
    function searchReaders() {
        if (busy) return
        keyword = search.text.trim()
        currentPage = 1
    }
    function loadReaders() {
        if (busy) return
        queryError = ""; ready = false
        readerQuery.start("/api/v1/readers", {})
    }
    function formatTime(value) { let d = new Date(value); return !value ? "未提供" : isNaN(d.getTime()) ? String(value) : Qt.formatDateTime(d, "yyyy-MM-dd HH:mm") }
    function finishRefresh(ok) {
        if (pendingSuccess !== "") { success = ok; feedback = pendingSuccess + (ok ? "" : "；列表更新失败，请刷新"); pendingSuccess = "" }
    }
    AdminPagedQuery {
        id: readerQuery
        onCompleted: function(rows) {
            if (!rows.every(r => typeof r.username === "string" && typeof r.display_name === "string" && typeof r.is_active === "boolean")) { page.queryError = "读者资料不完整"; page.finishRefresh(false); return }
            page.readers = rows; page.ready = true
            page.currentPage = Math.max(1, Math.min(page.currentPage, page.totalPages))
            page.finishRefresh(true)
        }
        onFailed: function(message) { page.queryError = message; page.finishRefresh(false) }
    }
    function openEditor(row) {
        if (busy || !ready) return
        selectedReader = row; editing = row !== null; formError = ""
        usernameField.text = editing ? row.username : ""
        nameField.text = editing ? row.display_name : ""
        emailField.text = editing ? row.email || "" : ""
        passwordField.text = ""; editor.open()
    }
    function submitReader() {
        if (busy) return
        let name = nameField.text.trim(), email = emailField.text.trim(), username = usernameField.text.trim()
        if (!name || (!editing && !username)) { formError = "请填写读者姓名和账号"; return }
        if (!editing && passwordField.text.length < 8) { formError = "初始密码至少 8 个字符"; return }
        if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { formError = "请输入有效邮箱，或留空"; return }
        let body = {}
        if (editing) {
            if (name !== selectedReader.display_name) body.display_name = name
            if (email !== (selectedReader.email || "")) body.email = email || null
            if (!Object.keys(body).length) { formError = "没有修改内容"; return }
            sendWrite("PATCH", body)
        } else sendWrite("POST", {username:username, password:passwordField.text, display_name:name, email:email || null})
    }
    function openStatus(row) { if (!busy && ready) { selectedReader = row; formError = ""; statusDialog.open() } }
    function sendWrite(method, body) {
        if (busy) return
        writeMethod = method; formError = ""; feedback = ""
        statusAction = statusDialog.opened
        // 不把密码保存在待核验的快照中。
        submittedBody = method === "POST" ? {username:body.username, display_name:body.display_name} : body
        writeId = ApiClient.request(method, method === "POST" ? "/api/v1/readers" : "/api/v1/readers/" + readerQuery.normalizeId(selectedReader.id), {}, body, true)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.writeId === "" || id !== page.writeId) return
            page.writeId = ""
            let expected = page.writeMethod === "POST" ? 201 : page.writeMethod === "DELETE" ? 204 : 200
            if (!result.ok || result.status !== expected) {
                page.formError = result.code === "RESOURCE_IN_USE" ? "该读者还有未归还图书，请先办理归还" : result.code === "DUPLICATE_RESOURCE" ? "账号已存在" : readerQuery.errorText(result)
                if (result.errorKind === "network" || result.errorKind === "json" || result.status >= 500 || (result.status >= 200 && result.status < 300)) {
                    editor.close(); statusDialog.close(); page.success = false; page.feedback = "操作结果未确认，请核对最新资料"; page.loadReaders()
                }
                return
            }
            let row = result.body ? result.body.data : null
            if (page.writeMethod !== "DELETE" && (!row || !readerQuery.normalizeId(row.id) || (page.writeMethod === "PATCH" && readerQuery.normalizeId(row.id) !== readerQuery.normalizeId(page.selectedReader.id)) || !Object.keys(page.submittedBody).every(k => (row[k] ?? null) === page.submittedBody[k]))) {
                editor.close(); statusDialog.close(); page.success = false; page.feedback = "服务器返回的资料未能确认修改，请核对最新记录"; page.loadReaders(); return
            }
            page.pendingSuccess = page.writeMethod === "DELETE" ? "账号已停用" : page.statusAction ? "账号已恢复" : page.writeMethod === "POST" ? "读者新增成功" : "资料修改成功"
            editor.close(); statusDialog.close(); page.loadReaders()
        }
    }
    Component.onCompleted: loadReaders()
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 20; spacing: 10
        // 固定标题与搜索区高度，避免查询状态变化时控件上下移动。
        Label {
            text: "读者管理"; font.pixelSize: 24; font.bold: true
            Layout.fillWidth: true
            Layout.minimumHeight: 36; Layout.preferredHeight: 36; Layout.maximumHeight: 36
            verticalAlignment: Text.AlignVCenter
        }
        RowLayout {
            Layout.fillWidth: true; enabled: !page.busy
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            spacing: 8
            AdminField {
                id: search; Layout.fillWidth: true; Layout.fillHeight: true
                placeholderText: "搜索读者姓名或账号"; maximumLength: 100
                onAccepted: page.searchReaders()
            }
            ComboBox {
                id: stateBox; model: ["全部状态","正常","已停用"]
                Layout.preferredWidth: 140; Layout.fillHeight: true
                onActivated: page.currentPage = 1
            }
            AdminButton { text: "搜索"; primaryAction: true; Layout.fillHeight: true; onClicked: page.searchReaders() }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 42; Layout.preferredHeight: 42; Layout.maximumHeight: 42
            spacing: 8
            AdminButton { text: "＋ 新增读者"; primaryAction: true; Layout.fillHeight: true; enabled: page.ready && !page.busy; onClicked: page.openEditor(null) }
            AdminButton { text: "刷新"; Layout.fillHeight: true; enabled: !page.busy; onClicked: page.loadReaders() }
            Item { Layout.fillWidth: true }
        }
        // 固定表格区域：加载、错误、空结果只改变区域内的文字，不改变布局。
        Item {
            Layout.fillWidth: true; Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            // 表头与数据行共用列宽；窄窗口可横向滚动。
            Flickable {
                id: readersTable
                anchors.fill: parent
                clip: true; flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: Math.max(width, 900); contentHeight: height
                readonly property int leftInset: 10
                readonly property int rightInset: 18
                readonly property int columnGap: 10
                readonly property int stateWidth: 90
                readonly property int actionWidth: 190
                readonly property int freeWidth: Math.floor(contentWidth - leftInset - rightInset - 3 * columnGap - stateWidth - actionWidth)
                readonly property int nameWidth: Math.floor(freeWidth * 0.45)
                readonly property int emailWidth: freeWidth - nameWidth
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                ColumnLayout {
                    width: readersTable.contentWidth
                    height: Math.max(0, readersTable.height - (readersTable.contentWidth > readersTable.width ? 14 : 0))
                    spacing: 4
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 32
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: readersTable.leftInset; anchors.rightMargin: readersTable.rightInset
                            spacing: readersTable.columnGap
                            Label { text: "姓名 / 账号"; font.bold: true; Layout.minimumWidth: readersTable.nameWidth; Layout.preferredWidth: readersTable.nameWidth; Layout.maximumWidth: readersTable.nameWidth; horizontalAlignment: Text.AlignLeft; elide: Text.ElideRight }
                            Label { text: "邮箱 / 开户时间"; font.bold: true; Layout.minimumWidth: readersTable.emailWidth; Layout.preferredWidth: readersTable.emailWidth; Layout.maximumWidth: readersTable.emailWidth; horizontalAlignment: Text.AlignLeft; elide: Text.ElideRight }
                            Label { text: "状态"; font.bold: true; Layout.minimumWidth: readersTable.stateWidth; Layout.preferredWidth: readersTable.stateWidth; Layout.maximumWidth: readersTable.stateWidth; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
                            Label { text: "操作"; font.bold: true; Layout.minimumWidth: readersTable.actionWidth; Layout.preferredWidth: readersTable.actionWidth; Layout.maximumWidth: readersTable.actionWidth; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
                        }
                    }
                    ListView {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 4
                        // 列表视口始终保留，只在数据就绪后显示记录。
                        model: page.ready && !page.loading ? page.filteredReaders.slice((page.currentPage-1)*20, page.currentPage*20) : []
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: ListView.view.width; height: 76; radius: 6; color: "#f5f7fa"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: readersTable.leftInset; anchors.rightMargin: readersTable.rightInset
                                anchors.topMargin: 6; anchors.bottomMargin: 6; spacing: readersTable.columnGap
                                ColumnLayout { Layout.minimumWidth: readersTable.nameWidth; Layout.preferredWidth: readersTable.nameWidth; Layout.maximumWidth: readersTable.nameWidth; spacing: 4
                                    Label { Layout.fillWidth: true; text: row.modelData.display_name; textFormat: Text.PlainText; color: "#303133"; font.bold: true; elide: Text.ElideRight }
                                    Label { Layout.fillWidth: true; text: row.modelData.username; textFormat: Text.PlainText; elide: Text.ElideRight; color: "#606266" }
                                }
                                ColumnLayout { Layout.minimumWidth: readersTable.emailWidth; Layout.preferredWidth: readersTable.emailWidth; Layout.maximumWidth: readersTable.emailWidth; spacing: 4
                                    Label { Layout.fillWidth: true; text: row.modelData.email || "未填写"; textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 12 }
                                    Label { Layout.fillWidth: true; text: page.formatTime(row.modelData.created_at); font.pixelSize: 12; elide: Text.ElideRight }
                                }
                                Label { Layout.minimumWidth: readersTable.stateWidth; Layout.preferredWidth: readersTable.stateWidth; Layout.maximumWidth: readersTable.stateWidth; text: row.modelData.is_active ? "正常" : "已停用"; horizontalAlignment: Text.AlignHCenter; textFormat: Text.PlainText; elide: Text.ElideRight; color: row.modelData.is_active ? "#27834b" : "#909399" }
                                Item { Layout.minimumWidth: readersTable.actionWidth; Layout.preferredWidth: readersTable.actionWidth; Layout.maximumWidth: readersTable.actionWidth; Layout.fillHeight: true
                                    RowLayout { anchors.centerIn: parent; spacing: 6
                                        AdminButton { text: "编辑"; enabled: !page.busy; onClicked: page.openEditor(row.modelData) }
                                        AdminButton { text: row.modelData.is_active ? "停用" : "恢复"; dangerAction: row.modelData.is_active; enabled: !page.busy; onClicked: page.openStatus(row.modelData) }
                                    }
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
                visible: !(page.ready && !page.loading) || text !== ""
                text: page.loading ? "正在加载读者…" : page.queryError !== "" ? page.queryError : page.ready && page.filteredReaders.length === 0 ? "暂无匹配读者" : ""
                color: page.queryError !== "" ? "#c45656" : "#909399"
            }
        }
        // 分页和反馈共用固定底栏；提示出现或消失不挤动表头及列表。
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 64; Layout.preferredHeight: 64; Layout.maximumHeight: 64
            spacing: 12
            RowLayout {
                enabled: page.ready && !page.busy
                AdminButton { text: "上一页"; enabled: page.currentPage > 1; onClicked: page.currentPage-- }
                Label { text: page.ready ? page.totalPages ? page.currentPage + " / " + page.totalPages : "0 / 0" : "—" }
                AdminButton { text: "下一页"; enabled: page.currentPage < page.totalPages; onClicked: page.currentPage++ }
                Label { text: page.ready ? "共 " + page.filteredReaders.length + " 位读者" : "" }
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
                }
            }
        }
    }
    AdminDialog {
        id: editor
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(510, parent.width - 30); height: Math.min(480, parent.height - 30)
        title: page.editing ? "编辑读者资料" : "新增读者"; closePolicy: Popup.NoAutoClose
        onClosed: passwordField.text = ""
        contentItem: ScrollView {
            id: formScroll; clip: true; contentWidth: availableWidth
            ColumnLayout {
                width: formScroll.availableWidth; enabled: !page.saving
                Label { text: "读者账号 *" }
                AdminField { id: usernameField; Layout.fillWidth: true; readOnly: page.editing; maximumLength: 64 }
                Label { text: "初始密码 *（至少 8 字符）"; visible: !page.editing }
                AdminField { id: passwordField; Layout.fillWidth: true; visible: !page.editing; echoMode: TextInput.Password }
                Label { text: "读者姓名 *" }
                AdminField { id: nameField; Layout.fillWidth: true; maximumLength: 100 }
                Label { text: "邮箱（可选）" }
                AdminField { id: emailField; Layout.fillWidth: true }
                Label { Layout.fillWidth: true; text: page.formError; visible: text !== ""; color: "#c45656"; wrapMode: Text.Wrap }
            }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: editor.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: page.saving ? "保存中…" : "保存"; primaryAction: true; enabled: !page.busy && (!page.editing || (page.selectedReader && (nameField.text.trim() !== page.selectedReader.display_name || emailField.text.trim() !== (page.selectedReader.email || "")))); onClicked: page.submitReader(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
    AdminDialog {
        id: statusDialog
        parent: Overlay.overlay; anchors.centerIn: parent; width: Math.min(460, parent.width - 30); closePolicy: Popup.NoAutoClose
        title: page.selectedReader && page.selectedReader.is_active ? "确认停用账号" : "确认恢复账号"
        contentItem: ColumnLayout {
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: !page.selectedReader ? "" : page.selectedReader.is_active ? "停用“" + page.selectedReader.display_name + "”的账号？停用后不能登录或借书，历史借阅记录仍会保留。" : "恢复“" + page.selectedReader.display_name + "”的账号？恢复后读者可正常登录。" }
            Label { Layout.fillWidth: true; text: page.formError; color: "#c45656"; visible: text !== ""; wrapMode: Text.Wrap }
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Rectangle { color: "transparent" }
            AdminButton { text: "取消"; enabled: !page.saving; onClicked: statusDialog.close(); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
            AdminButton { text: page.saving ? "处理中…" : "确认"; dangerAction: page.selectedReader ? page.selectedReader.is_active : false; primaryAction: true; enabled: !page.busy; onClicked: page.sendWrite(page.selectedReader.is_active ? "DELETE" : "PATCH", page.selectedReader.is_active ? null : {is_active:true}); DialogButtonBox.buttonRole: DialogButtonBox.ActionRole }
        }
    }
}
