import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 独立详情页：接收外层传入的图书数据，只显示信息和发出返回信号。
Page {
    id: detailPage
    property var book: ({})
    signal backRequested()
    background: Rectangle { color: "#f5f6f8" }

    // null、未提供的字段和空文字统一显示“暂无”，数字 0 则正常保留。
    function field(value) {
        return value === undefined || value === null || String(value).trim() === ""
                ? "暂无" : String(value)
    }

    ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        contentHeight: pageContent.implicitHeight + 48
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            id: pageContent
            width: Math.max(0, Math.min(1100, scroll.availableWidth - 48))
            x: (scroll.availableWidth - width) / 2
            y: 24
            spacing: 20

            Button {
                text: "← 返回图书大厅"
                flat: true
                onClicked: detailPage.backRequested()
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: information.implicitHeight + 48
                radius: 12
                color: "white"

                RowLayout {
                    id: information
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 24
                    spacing: 32

                    Rectangle {
                        Layout.preferredWidth: 200
                        Layout.preferredHeight: 280
                        Layout.alignment: Qt.AlignTop
                        radius: 8
                        color: "#f1f3f6"
                        Image {
                            id: cover
                            anchors.fill: parent
                            anchors.margins: 8
                            // 封面字段暂未确认，保留入口，缺图时显示占位。
                            source: detailPage.book.cover_url || ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Label {
                            anchors.centerIn: parent
                            text: "暂无封面"
                            color: "#a0a7b3"
                            visible: cover.status !== Image.Ready
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        Label {
                            Layout.fillWidth: true
                            text: detailPage.field(detailPage.book.title)
                            textFormat: Text.PlainText
                            font.pixelSize: 26
                            font.bold: true
                            color: "#303b4c"
                            wrapMode: Text.Wrap
                        }
                        Label { text: "作者：" + detailPage.field(detailPage.book.author); Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { text: "出版社：" + detailPage.field(detailPage.book.publisher); Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { text: "ISBN：" + detailPage.field(detailPage.book.isbn); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        Label { text: "分类：" + detailPage.field(detailPage.book.category); Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { text: "出版信息：" + detailPage.field(detailPage.book.publish_date || detailPage.book.publish_year); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        Label { text: "馆藏总量：" + detailPage.field(detailPage.book.total_copies) + "    可借数量：" + detailPage.field(detailPage.book.available_copies); Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#2999d5" }
                        RowLayout {
                            Button {
                                text: "借阅（待接入）"
                                onClicked: actionDialog.open()
                            }
                            Button {
                                text: "收藏（待接入）"
                                onClicked: actionDialog.open()
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: descriptionContent.implicitHeight + 48
                radius: 12
                color: "white"
                ColumnLayout {
                    id: descriptionContent
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 24
                    spacing: 16
                    Label { text: "图书简介"; font.pixelSize: 18; font.bold: true; color: "#303b4c" }
                    Label {
                        Layout.fillWidth: true
                        text: detailPage.field(detailPage.book.description)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        lineHeight: 1.6
                        color: "#606266"
                    }
                    Label {
                        Layout.fillWidth: true
                        text: "当前展示列表接口提供的数据，独立详情接口尚未接通。"
                        color: "#909399"
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
    Dialog {
        id: actionDialog
        anchors.centerIn: parent
        title: "功能尚未接入"
        modal: true
        standardButtons: Dialog.Ok
        Label { text: "当前只展示图书信息，借阅和收藏功能后续接入。" }
    }
}
