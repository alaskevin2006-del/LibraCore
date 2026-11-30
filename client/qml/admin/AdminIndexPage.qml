pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LibraCore.Network 1.0

Page {
    id: page

    // 首页没有写操作
    readonly property bool saving: false

    // 通知 AdminHome 切换页面
    signal sectionRequested(string section)

    // 三项统计数量
    property string bookCount: "—"
    property string readerCount: "—"
    property string loanCount: "—"

    // 各项数据的查询状态
    property string bookMessage: ""
    property string readerMessage: ""
    property string loanMessage: ""

    // 记录请求编号
    property string readerRequest: ""
    property string loanRequest: ""

    readonly property bool loading:
        booksApi.loading ||
        readerRequest !== "" ||
        loanRequest !== ""

    background: Rectangle {
        color: "transparent"
    }

    // 刷新首页统计数据
    function refreshData() {
        if (loading)
            return

        bookCount = "—"
        readerCount = "—"
        loanCount = "—"

        bookMessage = "正在查询"
        readerMessage = "正在查询"
        loanMessage = "正在查询"

        // 查询图书总数
        booksApi.search("", 1, 1)

        // 查询读者总数
        readerRequest = ApiClient.request(
            "GET",
            "/api/v1/readers",
            { page: 1, page_size: 1 },
            null,
            true
        )

        // 查询借阅记录总数
        loanRequest = ApiClient.request(
            "GET",
            "/api/v1/loans",
            { page: 1, page_size: 1 },
            null,
            true
        )
    }

    // 使用公共图书查询模块
    BookService {
        id: booksApi

        onBooksReceived: function(books, meta) {
            page.bookCount = String(meta.total)
            page.bookMessage = "书目记录总数"
        }

        onStateChanged: {
            if (booksApi.error !== "") {
                page.bookMessage = booksApi.error
            }
        }
    }

    // 检查接口是否返回有效的统计数量
    function validTotal(result) {
        if (!result.ok || result.status !== 200)
            return false

        if (!result.body || !result.body.meta)
            return false

        let total = result.body.meta.total

        return Number.isSafeInteger(total) && total >= 0
    }

    // 将接口错误转换为简洁的提示
    function errorText(result) {
        if (result.status === 401)
            return "需要管理员登录"

        if (result.status === 403)
            return "没有查询权限"

        if (result.status === 404 || result.status === 405)
            return "接口待联调（HTTP " + result.status + "）"

        return result.message || "未取得有效数据"
    }

    // 接收读者和借阅查询结果
    Connections {
        target: ApiClient

        function onRequestFinished(id, result) {

            // 处理读者数量
            if (page.readerRequest !== "" &&
                    id === page.readerRequest) {

                page.readerRequest = ""

                if (page.validTotal(result)) {
                    page.readerCount =
                        String(result.body.meta.total)

                    page.readerMessage = "读者记录总数"
                } else {
                    page.readerMessage =
                        page.errorText(result)
                }
            }

            // 处理借阅记录数量
            if (page.loanRequest !== "" &&
                    id === page.loanRequest) {

                page.loanRequest = ""

                if (page.validTotal(result)) {
                    page.loanCount =
                        String(result.body.meta.total)

                    page.loanMessage = "借阅记录总数"
                } else {
                    page.loanMessage =
                        page.errorText(result)
                }
            }
        }
    }

    // 进入首页时自动查询
    Component.onCompleted: refreshData()

    // 首页内容
    ScrollView {
        id: homeScroll

        anchors.fill: parent
        clip: true

        contentWidth: availableWidth
        contentHeight: homeContent.implicitHeight + 40

        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            id: homeContent

            width: Math.max(0, homeScroll.availableWidth - 40)
            x: 20
            y: 20
            spacing: 20

            // 首页标题与刷新按钮
            RowLayout {
                Layout.fillWidth: true

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Label {
                        text: "管理员首页"
                        font.pixelSize: 26
                        font.bold: true
                        color: "#303133"
                    }

                    Label {
                        text: "馆藏与借阅业务概览"
                        color: "#909399"
                        font.pixelSize: 14
                    }
                }

                Button {
                    text: page.loading ? "正在查询" : "刷新数据"
                    enabled: !page.loading

                    onClicked: page.refreshData()
                }
            }

            // 三张统计卡片
            GridLayout {
                Layout.fillWidth: true

                columns: width < 650 ? 1 : 3
                columnSpacing: 20
                rowSpacing: 20

                Repeater {
                    model: [
                        {
                            title: "图书书目",
                            count: page.bookCount,
                            message: page.bookMessage,
                            section: "books",
                            buttonText: "图书管理"
                        },
                        {
                            title: "读者账号",
                            count: page.readerCount,
                            message: page.readerMessage,
                            section: "readers",
                            buttonText: "读者管理"
                        },
                        {
                            title: "借阅记录",
                            count: page.loanCount,
                            message: page.loanMessage,
                            section: "loans",
                            buttonText: "借阅管理"
                        }
                    ]

                    delegate: Rectangle {
                        id: dataCard

                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 190

                        radius: 12
                        color: "white"
                        border.color: "#ebeef5"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 10

                            Label {
                                text: dataCard.modelData.title
                                color: "#606266"
                                font.pixelSize: 16
                            }

                            Label {
                                text: dataCard.modelData.count
                                color: "#409eff"
                                font.pixelSize: 36
                                font.bold: true
                            }

                            Label {
                                Layout.fillWidth: true
                                text: dataCard.modelData.message
                                color: "#909399"
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }

                            Item {
                                Layout.fillHeight: true
                            }

                            Button {
                                text: dataCard.modelData.buttonText
                                flat: true

                                onClicked: {
                                    page.sectionRequested(
                                        dataCard.modelData.section
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // 统计图区域
            Label {
                text: "数据统计"
                font.pixelSize: 20
                font.bold: true
                color: "#303133"
            }

            GridLayout {
                Layout.fillWidth: true

                columns: width < 650 ? 1 : 2
                columnSpacing: 20
                rowSpacing: 20

                Repeater {
                    model: [
                        {
                            title: "图书分类统计",
                            description: "按分类统计图书书目数量"
                        },
                        {
                            title: "图书借阅统计",
                            description: "按书目统计累计借阅次数"
                        }
                    ]

                    delegate: Rectangle {
                        id: chartCard

                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 280

                        color: "white"
                        radius: 12
                        border.color: "#ebeef5"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 10

                            Label {
                                text: chartCard.modelData.title
                                font.pixelSize: 18
                                font.bold: true
                                color: "#303133"
                            }

                            Label {
                                text: chartCard.modelData.description
                                color: "#909399"
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Label {
                                    anchors.centerIn: parent
                                    text: "统计接口待接入"
                                    color: "#909399"
                                    font.pixelSize: 16
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}