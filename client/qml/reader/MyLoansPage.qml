import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Page {
    id: root
    // 先用于页面展示，后续由外层传入借阅记录。
    property var loans: []
    property bool loading: false
    property string message: ""
    signal refreshRequested()
    property bool previewMode: false
    property string keyword: ""
    property string statusFilter: "全部"
    readonly property int activeCount: loans.filter(loan => loan.status === "active").length
    readonly property var filteredLoans: loans.filter(function(loan) {
        let matchesStatus = statusFilter === "全部"
            || (statusFilter === "借阅中" && loan.status === "active")
            || (statusFilter === "已归还" && loan.status === "returned")
        return matchesStatus && String(loan.book_title || "").toLowerCase().includes(keyword.trim().toLowerCase())
    })
<<<<<<< HEAD
    function displayDate(value) {
        if (!value) return "—"
        let date = new Date(value)
        return isNaN(date.getTime()) ? String(value) : Qt.formatDateTime(date, "yyyy-MM-dd HH:mm")
    }
=======
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
    signal bookRequested(var book)
    background: Rectangle { color: "#f7f7f9" }

    ColumnLayout {
        anchors.fill: parent
        spacing: 16
        Label { text: root.message; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
        Button { text: root.loading ? "正在加载…" : "刷新借阅记录"; visible: !root.previewMode; enabled: !root.loading; onClicked: root.refreshRequested() }
        Label { text: "读者服务 / 我的借阅"; font.pixelSize: 12; color: "#909399" }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 130
            radius: 12
            color: "white"
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 12
                Label { Layout.alignment: Qt.AlignHCenter; text: "我的借阅"; font.pixelSize: 23; font.bold: true; color: "#303133" }
                Label { text: "记录每一次与好书的相遇。"; font.pixelSize: 12; color: "#909399" }
            }
        }
        Label {
            visible: root.previewMode
            text: "开发预览：以下为演示记录，不代表真实借阅。"
            color: "#909399"
            font.pixelSize: 12
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 18
            Repeater {
                model: [ { title: "总借阅数", count: root.loans.length },
                         { title: "借阅中", count: root.activeCount },
                         { title: "已归还", count: root.loans.filter(loan => loan.status === "returned").length } ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 100
                    radius: 12
                    color: "white"
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        Label { text: modelData.title; font.pixelSize: 12; color: "#606266" }
                        Label { text: modelData.count; font.pixelSize: 27; color: "#409eff" }
                    }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 12
            color: "white"
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 16
                RowLayout {
                    spacing: 12
                    TextField {
                        id: searchInput
                        Layout.preferredWidth: Math.min(300, root.width * 0.45)
                        Layout.preferredHeight: 34
                        placeholderText: "输入书名，寻找下一本好书"
                        font.pixelSize: 12
                        leftPadding: 12
                        background: Rectangle { radius: 6; color: "white"; border.color: searchInput.activeFocus ? "#409eff" : "#dce3de" }
                        onAccepted: root.keyword = text
                    }
                    Button {
                        id: searchButton
                        text: "搜索"
                        Layout.preferredHeight: 34
                        contentItem: Text { text: searchButton.text; color: "white"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: searchButton.down ? "#337ecc" : searchButton.hovered ? "#66b1ff" : "#409eff" }
                        onClicked: root.keyword = searchInput.text
                    }
                    Button {
                        id: resetButton
                        text: "重置"
                        Layout.preferredHeight: 34
                        contentItem: Text { text: resetButton.text; color: "#606266"; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { radius: 6; color: resetButton.hovered ? "#ecf5ff" : "white"; border.color: "#ebeef5" }
                        onClicked: { searchInput.clear(); root.keyword = "" }
                    }
                }
                RowLayout {
                    spacing: 12
                    Repeater {
                        model: ["全部", "借阅中", "已归还"]
                        delegate: Button {
                            id: filterButton
                            required property string modelData
                            text: modelData
                            contentItem: Text { text: filterButton.text; font.pixelSize: 12; color: root.statusFilter === filterButton.modelData ? "white" : "#606266"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            background: Rectangle { radius: 6; color: root.statusFilter === filterButton.modelData ? "#409eff" : "white"; border.color: root.statusFilter === filterButton.modelData ? "#409eff" : "#ebeef5" }
                            onClicked: root.statusFilter = modelData
                        }
                    }
                }
                // 表头和记录共用列宽，缩放窗口时保持对齐。
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 44
                    color: "#fafafa"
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
                                color: "#7a8a7e"
                            }
                        }
                    }
                }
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
                        width: records.width
                        height: 54
                        Row {
                            anchors.fill: parent
                            Repeater {
<<<<<<< HEAD
                                model: [loanRow.modelData.book_title || "暂无书名", root.displayDate(loanRow.modelData.borrowed_at), root.displayDate(loanRow.modelData.due_at), root.displayDate(loanRow.modelData.returned_at), loanRow.modelData.status === "active" ? "借阅中" : "已归还"]
=======
                                model: [loanRow.modelData.book_title || "暂无书名", loanRow.modelData.borrowed_at || "—", loanRow.modelData.due_at || "—", loanRow.modelData.returned_at || "—", loanRow.modelData.status === "active" ? "借阅中" : "已归还"]
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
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
                                    color: "#606266"
                                }
                            }
                            Button {
                                width: records.width * 0.144
                                height: 54
                                text: "查看详情"
                                enabled: !!loanRow.modelData.book
                                flat: true
                                contentItem: Text { text: "查看详情"; color: "#409eff"; font.pixelSize: 12; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignHCenter }
                                onClicked: root.bookRequested(loanRow.modelData.book)
                            }
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#ebeef5" }
                    }
                    Label { anchors.centerIn: parent; visible: records.count === 0; text: "暂无相关借阅记录"; color: "#909399"; font.pixelSize: 12 }
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                }
                Label {
                    Layout.fillWidth: true
                    font.pixelSize: 12
                    color: "#909399"
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
