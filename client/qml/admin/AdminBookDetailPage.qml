pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 图书详情只负责展示及发出操作信号，不重复编写网络请求。
Page {
    id: detail
    property var book: ({})
    property string note: ""
    property string feedback: ""
    property bool feedbackSuccess: false
    signal feedbackDismissed()
    property bool busy: false
    property bool hasBookId: false
    property bool canEdit: false
    property bool canManage: false
    property bool canArchive: false

    signal backRequested()
    signal refreshRequested()
    signal editRequested()
    signal copiesRequested()
    signal archiveRequested()

    background: Rectangle { color: "#f5f6f8" }

    function resetScroll() { detailScroll.contentY = 0 }

    // 缺少字段时提示未提供，不把未知库存当作 0。
    function valueText(value, fallback) {
        return value === undefined || value === null || String(value).trim() === ""
                ? fallback : String(value)
    }
    function countText(value) {
        return Number.isSafeInteger(value) && value >= 0 ? String(value) : "未知"
    }
    function statusText() {
        if (book.status === "active") return "在架"
        if (book.status === "archived") return "已下架"
        return "状态未知"
    }
    function publicationText() {
        // 旧列表可能只提供年份：仅用于显示，不把年份猜成完整日期。
        return valueText(book.published_on,
                         valueText(book.published_year, valueText(book.publish_year, "未提供")))
    }

    Flickable {
        id: detailScroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: Math.max(height, detailContent.height + 40)
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: detailContent
            x: (detailScroll.width - width) / 2
            y: 16
            width: Math.max(0, Math.min(1400, detailScroll.width - 40))
            height: implicitHeight
            spacing: 20

            RowLayout {
                Layout.fillWidth: true
                AdminButton {
                    text: "← 返回图书管理"
                    enabled: !detail.busy
                    onClicked: detail.backRequested()
                }
                Item { Layout.fillWidth: true }
                AdminButton {
                    text: "刷新"

                    enabled: detail.hasBookId && !detail.busy
                    onClicked: detail.refreshRequested()
                }
            }

            // 上方白色面板：封面及书目基本信息。
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: infoLayout.implicitHeight + 48
                radius: 12
                color: "white"
                border.color: "#ebeef5"

                RowLayout {
                    id: infoLayout
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 30

                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: Math.min(240, Math.max(120, infoLayout.width * 0.27))
                        Layout.preferredHeight: Layout.preferredWidth * 1.4
                        radius: 10
                        color: "#eef0f3"
                        clip: true

                        Image {
                            id: coverImage
                            anchors.fill: parent
                            anchors.margins: 4
                            // 旧契约没有封面字段。仅使用实际返回的 HTTPS 地址。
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
                            visible: coverImage.status !== Image.Ready
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 13

                        Label {
                            Layout.fillWidth: true
                            text: detail.valueText(detail.book.title, "未提供书名")
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: "#303133"
                            font.pixelSize: 30
                            font.bold: true
                        }

                        Repeater {
                            model: [
                                "作者：" + detail.valueText(detail.book.author, "未提供"),
                                "出版社：" + detail.valueText(detail.book.publisher, "未提供"),
                                "ISBN：" + detail.valueText(detail.book.isbn, "未提供"),
                                "分类：" + detail.valueText(detail.book.category, "未提供"),
                                "出版信息：" + detail.publicationText()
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
                            text: "馆藏总量：" + detail.countText(detail.book.total_copies)
                                  + "    可借数量：" + detail.countText(detail.book.available_copies)
                            color: "#2596ca"
                            font.pixelSize: 15
                            wrapMode: Text.Wrap
                        }
                        Label {
                            text: "书目状态：" + detail.statusText()
                            color: "#606266"
                            font.pixelSize: 14
                        }
                        Flow {
                            Layout.fillWidth: true
                            Layout.preferredHeight: implicitHeight
                            spacing: 8
                            AdminButton {
                                text: "编辑书目"
                                primaryAction: true
                                enabled: detail.canEdit && !detail.busy
                                onClicked: detail.editRequested()
                            }
                            AdminButton {
                                text: "管理馆藏"
                                primaryAction: true
                                enabled: detail.canManage && !detail.busy
                                onClicked: detail.copiesRequested()
                            }
                            AdminButton {
                                text: "下架书目"
                                dangerAction: true
                                enabled: detail.canArchive && !detail.busy
                                onClicked: detail.archiveRequested()
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: detail.canManage && !detail.canArchive && !detail.busy
                            text: "该书仍有未归还馆藏，请在全部归还后再下架。"
                            color: "#c45656"; wrapMode: Text.Wrap
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: !detail.busy && (!detail.canEdit || !detail.canManage)
                            text: !detail.hasBookId ? "缺少有效书目 ID，管理操作暂不可用。"
                                  : detail.book.status === "archived" ? "该书已下架。"
                                  : (!detail.canEdit ? "编辑需取得完整详情。" : "")
                                    + (!detail.canManage ? " 馆藏管理及下架需确认在架状态。" : "")
                            color: "#909399"
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            // 下方简介面板随正文高度增长，长简介可以滚动阅读。
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: introLayout.implicitHeight + 48
                radius: 12
                color: "white"
                border.color: "#ebeef5"
                ColumnLayout {
                    id: introLayout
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
                        text: detail.valueText(detail.book.description, "暂无简介")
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
                    AdminNotice {
                        Layout.fillWidth: true
                        message: detail.feedback; success: detail.feedbackSuccess
                        onDismissed: detail.feedbackDismissed()
                    }
                }
            }
        }
    }
}
