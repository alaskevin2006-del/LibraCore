import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Dialog {
    id: root
    property var book: ({})
    property var copies: []
    property int nextPage: 1
    signal loanCreated
    title: "确认借阅"
    modal: true
    width: 440
    anchors.centerIn: parent
    closePolicy: write.busy ? Popup.NoAutoClose : Popup.CloseOnEscape
    onOpened: {
        copies = [];
        nextPage = 1;
        loadCopies();
    }
    function loadCopies() {
        read.send("GET", "/api/v1/books/" + book.id + "/copies", {
            page: nextPage,
            page_size: 100
        }, null, false);
    }
    ApiRequest {
        id: read
        onSucceeded: function (data, meta) {
            root.copies = root.copies.concat(data.filter(item => item.status === "available"));
            if (root.nextPage < meta.total_pages) {
                root.nextPage++;
                root.loadCopies();
            }
        }
    }
    ApiRequest {
        id: write
        onSucceeded: {
            root.loanCreated();
            root.close();
        }
    }
    contentItem: ColumnLayout {
        Label {
            text: root.book.title || ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Label {
            text: "请选择馆藏副本条码"
        }
        ComboBox {
            id: selection
            Layout.fillWidth: true
            model: root.copies
            textRole: "barcode"
            enabled: !read.busy && !write.busy
        }
        Label {
            text: read.busy ? "正在查询副本…" : root.copies.length === 0 ? "暂无可借副本" : "应还日期以借阅成功后的记录为准"
        }
        Label {
            Layout.fillWidth: true
            text: read.error || write.error
            color: "#b42318"
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
    footer: DialogButtonBox {
        Button {
            text: "取消"
            enabled: !write.busy
            onClicked: root.close()
        }
        Button {
            text: write.busy ? "提交中…" : "确认借阅"
            enabled: !read.busy && !write.busy && selection.currentIndex >= 0
            onClicked: write.send("POST", "/api/v1/loans", {}, {
                copy_id: root.copies[selection.currentIndex].id
            })
        }
    }
}
