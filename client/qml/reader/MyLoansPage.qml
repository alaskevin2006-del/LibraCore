pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    property var loans: []
    property int pageNumber: 1
    property int totalPages: 0
    property int total: 0
    signal bookRequested(var book)
    function refresh() {
        let q = {
            page: pageNumber,
            page_size: 20
        };
        if (status.currentIndex > 0)
            q.status = status.currentIndex === 1 ? "active" : "returned";
        if (overdue.checked)
            q.overdue = "true";
        read.send("GET", "/api/v1/me/loans", q);
    }
    ApiRequest {
        id: read
        onSucceeded: function (data, meta) {
            root.loans = data;
            root.totalPages = meta.total_pages;
            root.total = meta.total;
        }
    }
    ApiRequest {
        id: write
        onSucceeded: root.refresh()
        onFailed: root.refresh()
    }
    ApiRequest {
        id: detail
        onSucceeded: function (data) {
            root.bookRequested(data);
        }
    }
    Component.onCompleted: refresh()
    ColumnLayout {
        anchors.fill: parent
        Label {
            text: "我的借阅"
            font.pixelSize: 24
        }
        RowLayout {
            ComboBox {
                id: status
                model: ["全部", "借阅中", "已归还"]
                onActivated: {
                    root.pageNumber = 1;
                    root.refresh();
                }
            }
            CheckBox {
                id: overdue
                text: "仅逾期"
                onToggled: {
                    root.pageNumber = 1;
                    root.refresh();
                }
            }
            Button {
                text: "刷新"
                enabled: !read.busy
                onClicked: root.refresh()
            }
            Label {
                text: "共 " + root.total + " 条"
            }
        }
        Label {
            text: read.error || write.error || detail.error
            color: "#b42318"
            textFormat: Text.PlainText
            visible: text !== ""
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: root.loans
            delegate: Frame {
                id: row
                required property var modelData
                width: ListView.view.width
                RowLayout {
                    anchors.fill: parent
                    ColumnLayout {
                        Layout.fillWidth: true
                        Label {
                            text: row.modelData.title
                            textFormat: Text.PlainText
                            font.bold: true
                        }
                        Label {
                            text: "条码：" + row.modelData.barcode
                            textFormat: Text.PlainText
                        }
                        Label {
                            text: "应还：" + new Date(row.modelData.due_at).toLocaleString()
                        }
                        Label {
                            text: row.modelData.status === "active" ? "借阅中" : "已归还"
                        }
                    }
                    Button {
                        text: "详情"
                        enabled: !detail.busy
                        onClicked: detail.send("GET", "/api/v1/books/" + row.modelData.book_id)
                    }
                    Button {
                        text: "归还"
                        enabled: row.modelData.status === "active" && !write.busy
                        onClicked: {
                            confirm.loanId = row.modelData.id;
                            confirm.open();
                        }
                    }
                }
            }
        }
        RowLayout {
            Button {
                text: "上一页"
                enabled: root.pageNumber > 1 && !read.busy
                onClicked: {
                    root.pageNumber--;
                    root.refresh();
                }
            }
            Label {
                text: root.pageNumber + " / " + Math.max(1, root.totalPages)
            }
            Button {
                text: "下一页"
                enabled: root.pageNumber < root.totalPages && !read.busy
                onClicked: {
                    root.pageNumber++;
                    root.refresh();
                }
            }
        }
    }
    Dialog {
        id: confirm
        property string loanId
        title: "确认归还该副本？"
        modal: true
        anchors.centerIn: parent
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: write.send("POST", "/api/v1/loans/" + loanId + "/return")
    }
}
