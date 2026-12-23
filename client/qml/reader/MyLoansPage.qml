import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Page {
    id: root
    // 先用于页面展示，后续由外层传入借阅记录。
    property var loans: []
    property bool loading: false
    property string message: ""
    // 请求刷新借阅记录
    signal refreshRequested()
    property bool previewMode: false
    property string keyword: ""
    property string statusFilter: "全部"
    // 统计正在借阅的图书数量
    readonly property int activeCount: loans.filter(loan => loan.status === "active").length
    property double nowTime: Date.now()
    // 判断借阅记录是否逾期
    function isOverdue(loan) {
        return loan.status === "active" && typeof loan.due_at === "string"
            && new Date(loan.due_at).getTime() < root.nowTime
    }
    readonly property int overdueCount: loans.filter(loan => root.isOverdue(loan)).length
    // 定时更新逾期状态
    Timer {
        interval: 60000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.nowTime = Date.now()
    }
    // 按关键词和借阅状态筛选记录
    readonly property var filteredLoans: loans.filter(function(loan) {
        let matchesStatus = statusFilter === "全部"
            || (statusFilter === "借阅中" && loan.status === "active")
            || (statusFilter === "已归还" && loan.status === "returned")
        return matchesStatus && String(loan.book_title || "").toLowerCase().includes(keyword.trim().toLowerCase())
    })
    // 格式化借阅日期
    function displayDate(value) {
        if (!value) return "—"
        let date = new Date(value)
        return isNaN(date.getTime()) ? String(value) : Qt.formatDateTime(date, "yyyy-MM-dd HH:mm")
    }
    signal bookRequested(var book)
    background: Rectangle { color: "#f6f8f3" }

    ColumnLayout {
        anchors.fill: parent
        spacing: 16
        Label { text: root.message; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
        // 手动刷新借阅记录
        Button { text: root.loading ? "正在加载…" : "刷新借阅记录"; visible: !root.previewMode; enabled: !root.loading; onClicked: root.refreshRequested() }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 130
            radius: 12
            color: "#e2ede1"
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 12
                Label { Layout.alignment: Qt.AlignHCenter; text: "我的借阅"; font.pixelSize: 27; font.family: "SimSun"; font.bold: true; color: "#203f36" }
                Label { text: "记录每一次与好书的相遇。"; font.pixelSize: 12; color: "#62736b" }
            }
        }
        Label {
            visible: root.previewMode
            text: "开发预览：以下为演示记录，不代表真实借阅。"
            color: "#62736b"
            font.pixelSize: 12
        }
        Rectangle {
            visible: root.overdueCount > 0
            Layout.fillWidth: true
            implicitHeight: 40
            radius: 8
            color: "#fce6e5"
            Label {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 16
                text: "您有 " + root.overdueCount + " 本图书已逾期，请尽快归还。"
                color: "#ac3434"
                font.pixelSize: 14
                font.bold: true
            }
        }
        // 汇总借阅数量和逾期情况
        RowLayout {
            Layout.fillWidth: true
            spacing: 18
            Repeater {
                model: [ { title: "总借阅数", count: root.loans.length },
                         { title: "借阅中", count: root.activeCount },
                         { title: "已逾期", count: root.overdueCount },
                         { title: "已归还", count: root.loans.filter(loan => loan.status === "returned").length } ]
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: 100
                    radius: 12
                    color: ["#e2ede1", "#e1edee", "#fce6e5", "#f6ead3"][index]
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        Label { text: modelData.title; font.pixelSize: 15; color: "#536b60" }
                        Label { text: modelData.count; font.family: "Georgia"; font.bold: true; font.pixelSize: 30; color: ["#305e4d", "#426e77", "#ac3434", "#987243"][index] }
                    }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: "#fffefa"
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 16
                // 搜索并重置借阅关键词
                RowLayout {
                    spacing: 12
                    TextField {
                        id: searchInput
                        Layout.preferredWidth: Math.min(300, root.width * 0.45)
                        Layout.preferredHeight: 34
                        placeholderText: "输入书名，寻找下一本好书"
                        font.pixelSize: 12
                        leftPadding: 12
                        background: Rectangle { radius: 6; color: "#fffefa"; border.color: searchInput.activeFocus ? "#305e4d" : "#dce6da" }
                        onAccepted: root.keyword = text
                    }
                    Button {
                        id: searchButton
                        text: "搜索"
                        Layout.preferredHeight: 34
                        contentItem: Text { text: searchButton.text; color: "#fffefa"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: searchButton.down ? "#214637" : searchButton.hovered ? "#467961" : "#305e4d" }
                        onClicked: root.keyword = searchInput.text
                    }
                    Button {
                        id: resetButton
                        text: "重置"
                        Layout.preferredHeight: 34
                        contentItem: Text { text: resetButton.text; color: "#536b60"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: resetButton.hovered ? "#e2ede1" : "#fffefa"; border.color: "#dce6da" }
                        onClicked: { searchInput.clear(); root.keyword = "" }
                    }
                }
                // 切换借阅状态筛选条件
                RowLayout {
                    spacing: 12
                    Repeater {
                        model: ["全部", "借阅中", "已归还"]
                        delegate: Button {
                            id: filterButton
                            required property string modelData
                            text: modelData
                            contentItem: Text { text: filterButton.text; font.pixelSize: 12; color: root.statusFilter === filterButton.modelData ? "#fffefa" : "#536b60"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            background: Rectangle { radius: 6; color: root.statusFilter === filterButton.modelData ? "#305e4d" : "#fffefa"; border.color: root.statusFilter === filterButton.modelData ? "#305e4d" : "#dce6da" }
                            onClicked: root.statusFilter = modelData
                        }
                    }
                }
                // 表头和记录共用列宽，缩放窗口时保持对齐。
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 44
                    color: "#e2ede1"
                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: ["图书名称", "借出日期", "应还日期", "实还日期", "状态", "操作"]
                            delegate: Label {
                                required property string modelData
                                required property int index
                                width: index === 0 ? parent.width * 0.28 : parent.width * 0.144
                                height: 44
                                leftPadding: 12
                                verticalAlignment: Text.AlignVCenter
                                text: modelData
                                font.pixelSize: 12
                                color: "#62736b"
                            }
                        }
                    }
                }
                // 逐行显示借阅记录
                ListView {
                    id: records
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.filteredLoans
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Item {
                        id: loanRow
                        required property var modelData
                        readonly property bool overdue: root.isOverdue(modelData)
                        readonly property string statusText: overdue ? "已逾期" : modelData.status === "active" ? "借阅中" : "已归还"
                        width: records.width
                        height: 54
                        Row {
                            anchors.fill: parent
                            Repeater {
                                model: [loanRow.modelData.book_title || "暂无书名", root.displayDate(loanRow.modelData.borrowed_at), root.displayDate(loanRow.modelData.due_at), root.displayDate(loanRow.modelData.returned_at), loanRow.statusText]
                                delegate: Label {
                                    required property var modelData
                                    required property int index
                                    width: index === 0 ? records.width * 0.28 : records.width * 0.144
                                    height: 54
                                    leftPadding: 12
                                    rightPadding: 8
                                    verticalAlignment: Text.AlignVCenter
                                    text: modelData
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    color: loanRow.overdue && (index === 2 || index === 4) ? "#ac3434" : "#536b60"
                                }
                            }
                            // 打开该条记录对应的图书详情
                            Button {
                                width: records.width * 0.144
                                height: 54
                                text: "查看详情"
                                enabled: !!loanRow.modelData.book
                                flat: true
                                contentItem: Text { text: "查看详情"; color: "#305e4d"; font.pixelSize: 12; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter }
                                onClicked: root.bookRequested(loanRow.modelData.book)
                            }
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#dce6da" }
                    }
                    // 提示当前没有匹配的记录
                    Label { anchors.centerIn: parent; visible: records.count === 0; text: "暂无相关借阅记录"; color: "#62736b"; font.pixelSize: 12 }
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                }
                Label {
                    Layout.fillWidth: true
                    font.pixelSize: 12
                    color: "#62736b"
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
