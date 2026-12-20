pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 展示书目资料，把编辑、馆藏等点击交回图书管理页。
Page {
    id: detail
    property var book: ({})
    property string note: ""
    property string feedback: ""
    property bool show_success: false
    signal close_tip()
    property bool busy: false
    property bool has_book_id: false
    property bool can_edit: false
    property bool can_change: false
    property bool can_remove: false

    signal go_back()
    signal ask_reload()
    signal ask_edit()
    signal ask_copies()
    signal ask_remove()

    background: Rectangle { color: "#f5f6f8" }

    function scroll_top() { detail_scroll.contentY = 0 }

    function field_text(value, fallback) {
        return value === undefined || value === null || String(value).trim() === ""
                ? fallback : String(value)
    }
    function count_text(value) {
        return Number.isSafeInteger(value) && value >= 0 ? String(value) : "未知"
    }
    function status_text() {
        if (book.status === "active") return "在架"
        if (book.status === "archived") return "已下架"
        return "状态未知"
    }
    function date_text() {
        // 接口只给年份时，详情就只显示年份。
        return field_text(book.published_on,
                         field_text(book.published_year, field_text(book.publish_year, "未提供")))
    }

    Flickable {
        id: detail_scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, detail_content.height + 40)
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: detail_content
            x: (detail_scroll.width - width) / 2
            y: 16
            width: Math.max(0, Math.min(1400, detail_scroll.width - 40))
            height: implicitHeight
            spacing: 20

            RowLayout {
                Layout.fillWidth: true
                AdminButton {
                    text: "← 返回图书管理"
                    enabled: !detail.busy
                    onClicked: detail.go_back()
                }
                Item { Layout.fillWidth: true }
                AdminButton {
                    text: "刷新"

                    enabled: detail.has_book_id && !detail.busy
                    onClicked: detail.ask_reload()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: detail_layout.implicitHeight + 48
                radius: 12
                color: "white"
                border.color: "#ebeef5"

                RowLayout {
                    id: detail_layout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 30

                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: Math.min(240, Math.max(120, detail_layout.width * 0.27))
                        Layout.preferredHeight: Layout.preferredWidth * 1.4
                        radius: 10
                        color: "#eef0f3"
                        clip: true

                        Image {
                            id: book_cover
                            anchors.fill: parent
                            anchors.margins: 4
                            // 接口给出 HTTPS 封面地址时才载入图片。
                            source: typeof detail.book.cover_url === "string"
                                    && /^https:\/\//i.test(detail.book.cover_url)
                                    ? detail.book.cover_url : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Label {
                            anchors.centerIn: parent
                            text: "暂无封面"
                            color: "#a0a8b4"
                            visible: book_cover.status !== Image.Ready
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 13

                        Label {
                            Layout.fillWidth: true
                            text: detail.field_text(detail.book.title, "未提供书名")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: "#303133"
                            font.pixelSize: 30
                            font.bold: true
                        }

                        Repeater {
                            model: [
                                "作者：" + detail.field_text(detail.book.author, "未提供"),
                                "出版社：" + detail.field_text(detail.book.publisher, "未提供"),
                                "ISBN：" + detail.field_text(detail.book.isbn, "未提供"),
                                "分类：" + detail.field_text(detail.book.category, "未提供"),
                                "出版信息：" + detail.date_text()
                            ]
                            delegate: Label {
                                required property string modelData
                                Layout.fillWidth: true
                                text: modelData
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                color: "#303133"
                                font.pixelSize: 15
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: "馆藏总量：" + detail.count_text(detail.book.total_copies)
                                  + "    可借数量：" + detail.count_text(detail.book.available_copies)
                            color: "#2596ca"
                            font.pixelSize: 15
                            wrapMode: Text.Wrap
                        }
                        Label {
                            text: "书目状态：" + detail.status_text()
                            color: "#606266"
                            font.pixelSize: 14
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.preferredHeight: implicitHeight
                            spacing: 8
                            AdminButton {
                                text: "编辑书目"
                                main_button: true
                                enabled: detail.can_edit && !detail.busy
                                onClicked: detail.ask_edit()
                            }
                            AdminButton {
                                text: "管理馆藏"
                                main_button: true
                                enabled: detail.can_change && !detail.busy
                                onClicked: detail.ask_copies()
                            }
                            AdminButton {
                                text: "下架书目"
                                red_button: true
                                enabled: detail.can_remove && !detail.busy
                                onClicked: detail.ask_remove()
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: detail.can_change && !detail.can_remove && !detail.busy
                            text: "该书仍有未归还馆藏，请在全部归还后再下架。"
                            color: "#c45656"; wrapMode: Text.Wrap
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: !detail.busy && (!detail.can_edit || !detail.can_change)
                            text: !detail.has_book_id ? "缺少有效书目 ID，管理操作暂不可用。"
                                  : detail.book.status === "archived" ? "该书已下架。"
                                  : (!detail.can_edit ? "编辑需取得完整详情。" : "")
                                    + (!detail.can_change ? " 馆藏管理及下架需确认在架状态。" : "")
                            color: "#909399"
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: intro_layout.implicitHeight + 48
                radius: 12
                color: "white"
                border.color: "#ebeef5"
                ColumnLayout {
                    id: intro_layout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 16
                    Label {
                        text: "图书简介"
                        color: "#303133"
                        font.pixelSize: 22
                        font.bold: true
                    }
                    Label {
                        Layout.fillWidth: true
                        text: detail.field_text(detail.book.description, "暂无简介")
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: "#606266"
                        font.pixelSize: 15
                        lineHeight: 1.5
                    }
                    Label {
                        Layout.fillWidth: true
                        visible: detail.note !== ""
                        text: detail.note
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: "#909399"
                    }
                    Tips {
                        Layout.fillWidth: true
                        message: detail.feedback; success: detail.show_success
                        onDismissed: detail.close_tip()
                    }
                }
            }
        }
    }
}
