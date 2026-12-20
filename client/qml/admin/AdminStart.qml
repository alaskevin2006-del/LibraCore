pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import LibraCore.Network 1.0

Page { // 首页页面
    id: page
    signal go_section(string section) // 切花页面信号发通知给其他对象（外层页面可监听）
    // 三个卡片的数据文字
    property string book_count: "—"
    property string reader_count: "—"
    property string loan_count: "—"
    // 三个卡片两个图的状态说明文字
    property string book_message: ""
    property string reader_message: ""
    property string loan_message: ""
    property string kind_message: ""
    property string loan_chart_message: ""

    property string reader_request: "" // 保存读者查询的网络请求id ***
    property string loan_request: "" // 保存借阅统计的网络请求id
    property bool book_loading: false
    property int book_page: 1 // 当前正在查询的图书页码
    property int book_total: -1
    property var book_rows: [] // 保存已经获取的全部图书明细
    property var kind_rows: [] // 保存分类统计图的数据
    property var loan_chart_rows: [] // 保存借阅统计图的数据
    readonly property bool loading: book_loading || reader_request !== "" || loan_request !== ""
    background: null

    function error_text(result) { // 错误处理函数，接收网络请求结果result
        if (result.status === 401) return "需要管理员登录"
        if (result.status === 403) return "没有查询权限"
        return result.message || "未取得有效数据"
    }

    function reload_data() { // 刷新数据
        if (loading) return
        book_count = "—"
        reader_count = "—"
        loan_count = "—"
        book_message = "正在查询"
        reader_message = "正在查询"
        loan_message = "正在查询"
        kind_message = "正在读取分页数据…"
        loan_chart_message = "正在读取借阅统计…"
        book_rows = []
        kind_rows = []
        loan_chart_rows = []
        book_page = 1
        book_total = -1
        book_loading = true

        //异步请求
        book_search.search("", 1, 100) // 发起图书查询（关键词为空，查询第一页，一页最多100条）
        reader_request = ApiClient.request("GET", "/api/v1/readers",{ page: 1, page_size: 1 }, null, true)
        // ↑ 发起读者查询，通过项目公共网络模块 ApiClient 直接发送请求，后端返回JSON
        // GET是HTTP请求方法，读一条读者记录，后端分页元数据包含total
        // 第二项是接口
        // readerRequest 存的是请求id
        loan_request = ApiClient.request("GET", "/api/v1/stats", {}, null, true)
    }

    function book_load_fail(message) { // 查询失败，messgae是错误信息
        book_loading = false
        book_rows = []
        kind_rows = []
        book_message = message
        kind_message = "统计未完成：" + message
    }

    function got_books_page(books, meta) { // 接收当前页的图书数据与分页元数据
        if (!book_loading) return
        if (book_page === 1) {
            book_total = meta.total
            book_count = String(book_total)
        }
        let rows = book_rows.slice() // slice() 创建已有图书数组的副本
        for (let i = 0; i < books.length; i++) rows.push(books[i])
        book_rows = rows
        if (book_page < meta.total_pages) {
            book_message = "已读取 " + rows.length + " / " + book_total + " 条"
            book_page++
            Qt.callLater(function() {
                if (page.book_loading)
                    book_search.search("", page.book_page, 100)
            })
            return
        }

        let groups = [] // 按分类计数
        for (let i = 0; i < rows.length; i++) {
            let row = rows[i]
            let category = row.category
            let label
            if (!category) {
                label = "未分类"
            } else {
                label = category
            }

            let found = false
            for (let j = 0; j < groups.length; j++) {
                if (groups[j].label === label) {
                    groups[j].value++
                    found = true
                    break
                }
            }
            if (!found)
                groups.push({ label: label, value: 1 }) // 未找到则新建分类
        }
        groups.sort(function(a,b) { return b.value - a.value })
        kind_rows = groups
        book_loading = false
        book_message = "书目总数"
        kind_message = ""
    }

    function got_stats(result) { // 借阅总数和热门书目
        let data
        if (result.body) {
            data = result.body.data
        } else {
            data = result.body   // 即 undefined / null
        }
        if (!result.ok || result.status !== 200 || !data
                || !data.popular_books) {
            if (result.ok) {
                loan_chart_message = "统计响应格式错误"
            } else {
                loan_chart_message = error_text(result)
            }
            loan_message = loan_chart_message
            loan_chart_rows = []
            return
        }
        loan_count = String(data.total)
        loan_message = "借阅记录总数"
        const chart_rows = []
        for (let i = 0; i < data.popular_books.length; i++) {
            const book = data.popular_books[i]
            chart_rows.push({ key: String(book.id), label: book.title, value: book.count })
        }
        loan_chart_rows = chart_rows
        if (loan_chart_rows.length === 0) {
            loan_chart_message = "暂无借阅记录"
        } else {
            loan_chart_message = "累计借出最多的前 " + loan_chart_rows.length + " 种图书"
        }
    }

    BookService { // 自己监听自己（connections监听别的对象）
        id: book_search
        // 信号的接收与处理
        // C++网络部分收到数据后 emit booksReceived(books, meta)通知
        onBooksReceived: function(books, meta) { page.got_books_page(books, meta) } // 收到通知后处理
        onStateChanged: { // 监听服务状态变化
            if (page.book_loading && book_search.error !== "")
                page.book_load_fail(book_search.error)
        }
    }

    Connections { // 监听网络模块里ApiClinet的requestFinished 信号,发请求后
        target: ApiClient
        function onRequestFinished(id, result) {
            if (page.reader_request !== "" && id === page.reader_request) {
                page.reader_request = ""
                let meta
                if (result.body) {
                    meta = result.body.meta
                } else {
                     meta = result.body //
                }
                if (result.ok && result.status === 200 && meta) {
                    page.reader_count = String(meta.total)
                    page.reader_message = "读者记录总数"
                } else page.reader_message = page.error_text(result)
                return
            }
            if (page.loan_request !== "" && id === page.loan_request) {
                page.loan_request = ""
                page.got_stats(result)
            }
        }
    }
    // result 是 ApiClient 请求完成后，回调的对象，包含这次请求的结果（ok：请求成功，status：HTTP状态码，massage：错误信息，body：JSON内容：meta和data

    Component.onCompleted: reload_data() // 页面创建完就加载数据

    // 画
    Basic.ScrollView { // 可滚动容器
        id: scroll
        anchors.fill: parent
        clip: true // 超出 ScrollView 边界的子内容被裁剪
        contentWidth: availableWidth
        contentHeight: content.implicitHeight + 24 // ?
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff // 横向滚动条隐藏且不响应
        ColumnLayout { // 垂直布局
            id: content
            width: Math.max(0, scroll.availableWidth - 8) // 右边 8 px 留给滚动条
            spacing: 18 // 间隔
            RowLayout { // 标题，水平容器
                Layout.fillWidth: true
                ColumnLayout {
                    spacing: 4
                    Label { text: "管理员首页"; font.family: "SimSun"; font.pixelSize: 27; font.bold: true; color: "#203f36" }
                    Label { text: "馆藏与借阅业务概览"; color: "#62736b" }
                }
                Item { Layout.fillWidth: true } // 中间被空元素占满
                AdminButton { text: "刷新"; enabled: !page.loading; onClicked: page.reload_data() } // 自定义的 adminbutton
            }
            RowLayout { // 三个卡片区域
                Layout.fillWidth: true
                spacing: 18
                Repeater { // 根据数据列表model 和模板delegate 生成实例
                    model: [
                        { title: "图书书目", count: page.book_count},
                        { title: "读者账号", count: page.reader_count},
                        { title: "借阅记录", count: page.loan_count}
                    ]
                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1 // 等比分配宽度
                        Layout.preferredHeight: 172 // 固定高度
                        radius: 12 // 圆角
                        color: "#fffefa"
                        border.color: "#dce6da"
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16 // 边距
                            spacing: 8
                            // Label 显示文字
                            Label { text: card.modelData.title; color: "#203f36"; font.pixelSize: 20; font.bold: true } // 标题
                            Label { text: card.modelData.count; color: "#305e4d"; font.pixelSize: 34; font.bold: true } // 数字
                        }
                    }
                }
            }
            Label { text: "数据统计"; font.pixelSize: 20; font.bold: true; color: "#203f36" }
            RowLayout {
                Layout.fillWidth: true
                spacing: 18
                Rectangle { // 左图 分类饼图
                    id: kind_chart
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1 ///
                    Layout.preferredHeight: 360
                    radius: 12
                    color: "#fffefa"
                    border.color: "#dce6da"

                    property var colors: ["#305e4d", "#86aa86", "#d4a45c", "#c57962", "#62736b", "#85729c", "#528e98", "#987243"]

                    // 超过八组时，保留前七组，剩下的合成“其他分类”。
                    readonly property var show_rows: {
                        const rows = page.kind_rows
                        if (rows.length <= 8) return rows
                        const first_8_rows = rows.slice(0, 7)
                        let sum = 0
                        for (let i = 7; i < rows.length; i++)
                            sum += rows[i].value
                        first_8_rows.push({ label: "其他分类（" + (rows.length - 7) + " 类）", value: sum })
                        return first_8_rows
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 8
                        Label { text: "图书分类统计"; font.pixelSize: 18; font.bold: true; color: "#203f36" }
                        Label { Layout.fillWidth: true; text: page.kind_message; wrapMode: Text.Wrap; color: "#62736b" }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: kind_chart.show_rows.length === 0
                            Label { anchors.centerIn: parent; text: "暂无可展示的统计数据"; color: "#62736b" }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: kind_chart.show_rows.length > 0
                            spacing: 12
                            Canvas {
                                id: pie_draw
                                property var rows: kind_chart.show_rows
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                onRowsChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onVisibleChanged: if (visible) requestPaint()
                                onPaint: { // 上下文（context）是 Canvas 提供的一个"绘图工具包"对象
                                    const context = getContext("2d")
                                    context.clearRect(0, 0, width, height)
                                    let total = 0
                                    for (let i = 0; i < rows.length; i++)
                                        total += rows[i].value
                                    if (total <= 0) return

                                    const radius = Math.max(0, Math.min(width, height) / 2 - 8)
                                    let start = -Math.PI / 2
                                    for (let i = 0; i < rows.length; i++) {
                                        const angle = rows[i].value / total * 2 * Math.PI
                                        context.beginPath()
                                        context.moveTo(width / 2, height / 2)
                                        context.arc(width / 2, height / 2, radius, start, start + angle, false)
                                        context.closePath()
                                        context.fillStyle = kind_chart.colors[i % kind_chart.colors.length]
                                        context.fill()
                                        start += angle
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 6
                                Repeater {
                                    model: kind_chart.show_rows
                                    delegate: RowLayout {
                                        id: legend
                                        required property int index
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Rectangle { width: 11; height: 11; radius: 2; color: kind_chart.colors[legend.index % kind_chart.colors.length] }
                                        Label { Layout.fillWidth: true; text: legend.modelData.label; elide: Text.ElideRight; color: "#536b60" }
                                        Label { text: String(legend.modelData.value); color: "#203f36" }
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle { // 右图 借阅柱状图
                    id: loan_chart
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 360
                    radius: 12
                    color: "#fffefa"
                    border.color: "#dce6da"

                    readonly property int max_count: {
                        let max = 0
                        for (let i = 0; i < page.loan_chart_rows.length; i++) {
                            if (page.loan_chart_rows[i].value > max)
                                max = page.loan_chart_rows[i].value
                        }
                        return max
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 8
                        Label { text: "热门图书借阅排行"; font.pixelSize: 18; font.bold: true; color: "#203f36" }
                        Label { Layout.fillWidth: true; text: page.loan_chart_message; wrapMode: Text.Wrap; color: "#62736b" }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: page.loan_chart_rows.length === 0
                            Label { anchors.centerIn: parent; text: "暂无可展示的统计数据"; color: "#62736b" }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: page.loan_chart_rows.length > 0
                            spacing: 6
                            Repeater {
                                model: page.loan_chart_rows
                                delegate: ColumnLayout {
                                    id: bar
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: 1
                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Rectangle {
                                            anchors.bottom: parent.bottom
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: Math.max(0, Math.min(parent.width - 6, 40))
                                            height: {
                                                if (loan_chart.max_count > 0) {
                                                    return Math.max(0, parent.height - 24) * bar.modelData.value / loan_chart.max_count
                                                } else {
                                                    return 0
                                                }
                                            }
                                            radius: 4
                                            color: "#305e4d"
                                            Label { anchors.bottom: parent.top; anchors.horizontalCenter: parent.horizontalCenter; text: String(bar.modelData.value) }
                                        }
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: bar.modelData.label
                                        elide: Text.ElideRight
                                        color: "#536b60"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
