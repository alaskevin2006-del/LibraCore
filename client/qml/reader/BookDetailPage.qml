import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

// 独立详情页：接收外层传入的图书数据，只显示信息和发出返回信号。
Page {
    id: detailPage
    // 接收图书资料和借阅状态
    property var book: ({})
    property bool borrowed: false
    property bool borrowing: false
    property string message: ""
    property bool previewMode: false
    // 通知父页面提交借阅申请
    signal borrowRequested(var book)
    property var favoriteStore: null
    property string returnLabel: "图书大厅"
    signal backRequested()
    background: Rectangle { color: "#f6f8f3" }

    function showBorrowSuccess() {
        // 显示借阅成功提示
        notice.show("借阅成功", true)
    }

    footer: BottomNotice { id: notice }

    // 显示借阅过程中的提示消息
    onMessageChanged: if (message) notice.show(message)
    // 监听收藏变更和刷新错误
    Connections {
        target: detailPage.favoriteStore
        function onFavoriteChanged(bookId, added) {
            if (bookId === String(detailPage.book.id))
                notice.show(added ? "收藏成功" : "已取消收藏", true)
        }
        function onRefreshErrorChanged() {
            const error = detailPage.favoriteStore.refreshError
            if (error) notice.show(error)
        }
    }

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

            // 返回上一页
            Button {
                text: "← 返回" + detailPage.returnLabel
                flat: true
                onClicked: detailPage.backRequested()
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: information.implicitHeight + 48
                radius: 12
                color: "#fffefa"

                RowLayout {
                    id: information
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 24
                    spacing: 32

                    // 展示封面和缺图占位内容
                    Rectangle {
                        Layout.preferredWidth: 200
                        Layout.preferredHeight: 280
                        Layout.alignment: Qt.AlignTop
                        radius: 8
                        color: "#e2ede1"
                        Image {
                            id: cover
                            anchors.fill: parent
                            anchors.margins: 8
                            source: /^https:\/\//i.test(detailPage.book.cover_url)
                                    ? detailPage.book.cover_url : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Label {
                            anchors.centerIn: parent
                            text: "暂无封面"
                            color: "#62736b"
                            visible: cover.status !== Image.Ready
                        }
                    }

                    // 展示书名、作者和出版信息
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        Label {
                            Layout.fillWidth: true
                            text: detailPage.field(detailPage.book.title)
                            textFormat: Text.PlainText
                            font.pixelSize: 26
                            font.family: "SimSun"
                            font.bold: true
                            color: "#203f36"
                            wrapMode: Text.Wrap
                        }
                        Label { text: "作者：" + detailPage.field(detailPage.book.author); Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { text: "出版社：" + detailPage.field(detailPage.book.publisher); Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { text: "ISBN：" + detailPage.field(detailPage.book.isbn); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        Label { text: "分类：" + detailPage.field(detailPage.book.category); Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                        Label { text: "出版信息：" + detailPage.field(detailPage.book.published_on || detailPage.book.publish_date || detailPage.book.publish_year); Layout.fillWidth: true; wrapMode: Text.Wrap }
                        Label { text: "馆藏总量：" + detailPage.field(detailPage.book.total_copies) + "    可借数量：" + detailPage.field(detailPage.book.available_copies); Layout.fillWidth: true; wrapMode: Text.Wrap; color: "#305e4d" }
                        RowLayout {
                            // 根据借阅状态控制按钮并打开确认弹窗
                            Button {
                                id: borrowButton
                                text: detailPage.borrowing ? "正在借阅…" : detailPage.borrowed ? "已借阅" : "借阅"
                                enabled: !detailPage.borrowing && (detailPage.borrowed || Number(detailPage.book.available_copies) >= 0)
                                Layout.minimumWidth: 160
                                Layout.maximumWidth: 160
                                Layout.preferredWidth: 160
                                Layout.minimumHeight: 40
                                Layout.maximumHeight: 40
                                Layout.preferredHeight: 40
                                leftPadding: 20
                                rightPadding: 20
                                contentItem: Text {
                                    text: borrowButton.text
                                    font.pixelSize: 14
                                    color: detailPage.borrowed ? "#305e4d" : "#fffefa"
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                background: Rectangle {
                                    radius: 8
                                    color: detailPage.borrowed ? "#fffefa" : borrowButton.down ? "#214637" : borrowButton.hovered ? "#467961" : "#305e4d"
                                    border.color: "#305e4d"
                                    border.width: 1
                                }
                                onClicked: {
                                    if (detailPage.borrowed)
                                        notice.show("您已借阅，不能重复借阅")
                                    else if (Number(detailPage.book.available_copies) === 0)
                                        notice.show("当前可借数量为 0，暂时无法借阅")
                                    else
                                        borrowDialog.open()
                                }
                            }
                            // 切换收藏状态
                            Button {
                                id: favoriteButton
                                readonly property bool collected: detailPage.favoriteStore !== null && detailPage.favoriteStore.contains(detailPage.book)
                                Layout.minimumWidth: 160
                                Layout.maximumWidth: 160
                                Layout.preferredWidth: 160
                                Layout.minimumHeight: 40
                                Layout.maximumHeight: 40
                                Layout.preferredHeight: 40
                                leftPadding: 20
                                rightPadding: 20
                                contentItem: Text {
                                    text: favoriteButton.text
                                    font.pixelSize: 14
                                    color: favoriteButton.collected ? "#305e4d" : "#fffefa"
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                background: Rectangle {
                                    radius: 8
                                    color: favoriteButton.collected ? "#fffefa" : favoriteButton.down ? "#214637" : favoriteButton.hovered ? "#467961" : "#305e4d"
                                    border.color: "#305e4d"
                                    border.width: 1
                                }
                                text: detailPage.favoriteStore && detailPage.favoriteStore.contains(detailPage.book) ? "已收藏 · 取消收藏" : "加入收藏"
                                enabled: detailPage.favoriteStore !== null && !detailPage.favoriteStore.refreshing && detailPage.book.id !== undefined && detailPage.book.id !== null
                                onClicked: detailPage.favoriteStore.toggle(detailPage.book)
                            }
                        }
                    }
                }
            }

            // 展示图书简介
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: descriptionContent.implicitHeight + 48
                radius: 12
                color: "#fffefa"
                ColumnLayout {
                    id: descriptionContent
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 24
                    spacing: 16
                    Label { text: "图书简介"; font.pixelSize: 18; font.family: "SimSun"; font.bold: true; color: "#203f36" }
                    Label {
                        Layout.fillWidth: true
                        text: detailPage.field(detailPage.book.description)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        lineHeight: 1.6
                        color: "#536b60"
                    }
                }
            }
        }
    }
    // 确认借阅后把图书信息传给父页面
    BorrowConfirmDialog {
        id: borrowDialog
        book: detailPage.book
        previewMode: detailPage.previewMode
        submitting: detailPage.borrowing
        onAccepted: detailPage.borrowRequested(detailPage.book)
    }
}
