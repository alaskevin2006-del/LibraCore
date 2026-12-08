pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    property var rows: []
    property int pageNumber: 1
    property int totalPages: 0
    readonly property bool saving: write.busy
    function refresh() {
        read.send("GET", "/api/v1/announcements", {
            page: pageNumber,
            page_size: 20
        }, null, false);
    }
    ApiRequest {
        id: read
        onSucceeded: function (data, meta) {
            root.rows = data;
            root.totalPages = meta.total_pages;
        }
    }
    ApiRequest {
        id: write
        onSucceeded: {
            editor.close();
            root.refresh();
        }
    }
    Component.onCompleted: refresh()
    ColumnLayout {
        anchors.fill: parent
        RowLayout {
            Label {
                text: "公告管理"
                font.pixelSize: 24
            }
            Button {
                text: "发布公告"
                enabled: !write.busy
                onClicked: {
                    editor.editId = "";
                    heading.text = "";
                    body.text = "";
                    editor.open();
                }
            }
            Button {
                text: "刷新"
                enabled: !read.busy
                onClicked: root.refresh()
            }
        }
        Label {
            text: read.error || write.error
            color: "#b42318"
            textFormat: Text.PlainText
            visible: text !== ""
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.rows
            delegate: Frame {
                id: row
                required property var modelData
                width: ListView.view.width
                RowLayout {
                    anchors.fill: parent
                    Label {
                        Layout.fillWidth: true
                        text: row.modelData.title
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                    Button {
                        text: "编辑"
                        enabled: !write.busy
                        onClicked: {
                            editor.editId = row.modelData.id;
                            heading.text = row.modelData.title;
                            body.text = row.modelData.body;
                            editor.open();
                        }
                    }
                    Button {
                        text: "撤下"
                        enabled: !write.busy
                        onClicked: {
                            remove.itemId = row.modelData.id;
                            remove.open();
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
        id: editor
        property string editId: ""
        title: editId ? "编辑公告" : "发布公告"
        modal: true
        width: 560
        anchors.centerIn: parent
        closePolicy: write.busy ? Popup.NoAutoClose : Popup.CloseOnEscape
        contentItem: ColumnLayout {
            TextField {
                id: heading
                Layout.fillWidth: true
                placeholderText: "标题"
                maximumLength: 200
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: 240
                TextArea {
                    id: body
                    placeholderText: "正文"
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                }
            }
            Label {
                text: write.error
                color: "#b42318"
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
        }
        footer: DialogButtonBox {
            Button {
                text: "取消"
                enabled: !write.busy
                onClicked: editor.close()
            }
            Button {
                text: "保存"
                enabled: !write.busy && heading.text.trim() !== "" && body.text.trim() !== ""
                onClicked: write.send(editor.editId ? "PATCH" : "POST", "/api/v1/announcements" + (editor.editId ? "/" + editor.editId : ""), {}, {
                    title: heading.text.trim(),
                    body: body.text
                })
            }
        }
    }
    Dialog {
        id: remove
        property string itemId
        title: "确认撤下公告？"
        modal: true
        anchors.centerIn: parent
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: write.send("DELETE", "/api/v1/announcements/" + itemId)
    }
}
