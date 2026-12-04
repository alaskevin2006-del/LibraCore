// 允许内部 Component 明确引用外层 readerHome 等 ID。
pragma ComponentBehavior: Bound

import QtQuick          // Rectangle 等基础界面类型
import QtQuick.Controls // Page、StackView、Dialog、Label 等控件
import QtQuick.Layouts  // ColumnLayout 和 Layout 布局属性
// 导入公共组件所在的目录，使本文件能使用 ReaderNavigation。
import "../components"

// 读者端外壳：固定导航、页面栈和账户入口。
Page {
    // 本文件中用 readerHome 引用读者端根页面。
    id: readerHome
    property string displayName: "读者"
    property var currentUser: ({})
    property bool previewMode: false
    // 演示记录只用于开发预览，不代表服务端借阅。
    property var previewLoans: [
        { book_title: "编译原理", borrowed_at: "2026-12-01", due_at: "待规则确认", returned_at: "", status: "active",
          book: { id: "demo-compilers", available_copies: 2, title: "编译原理", author: "Alfred V. Aho", publisher: "机械工业出版社", isbn: "9787302330882", category: "计算机科学", publish_year: 2008, description: "开发预览图书，仅用于检查页面跳转。" } },
        { book_title: "活着", borrowed_at: "2026-11-20", due_at: "—", returned_at: "2026-11-28", status: "returned",
          book: { id: "demo-to-live", available_copies: 3, title: "活着", author: "余华", publisher: "作家出版社", isbn: "9787506365437", category: "文学", description: "开发预览图书，仅用于检查页面跳转。" } }
    ]
    signal logoutRequested()
    // 当前已打开的主页面标识，传给导航栏以显示选中状态。
    // 默认 home 对应平台首页；它只是字符串，不会自己切换页面。
    property string currentPage: "home"

    // 放在读者端外壳中，切换页面不会丢失；当前仅保存在本次运行内。
    QtObject {
        id: favoritesStore
        property var books: []
        function contains(book) {
            return book && book.id !== undefined && books.some(item => String(item.id) === String(book.id))
        }
        function toggle(book) {
            if (!book || book.id === undefined || book.id === null) return
            if (contains(book)) {
                books = books.filter(item => String(item.id) !== String(book.id))
            } else {
                let copy = {}
                for (let key in book) copy[key] = book[key]
                books = books.concat([copy])
            }
        }
    }
    function isBorrowed(book) {
        return previewMode && previewLoans.some(loan => loan.status === "active" && String(loan.book.id) === String(book.id))
    }
    // 按图书 ID 保存模拟库存。重新赋值整个对象，让 QML 通知页面更新。
    property var previewAvailability: ({})
    function currentBook(book) {
        if (!previewMode || previewAvailability[String(book.id)] === undefined) return book
        let copy = Object.assign({}, book)
        copy.available_copies = previewAvailability[String(book.id)]
        return copy
    }
    function simulateBorrow(book) {
        let current = currentBook(book)
        if (!previewMode || isBorrowed(book) || !(Number(current.available_copies) > 0)) return
        let counts = Object.assign({}, previewAvailability)
        counts[String(book.id)] = Number(current.available_copies) - 1
        previewAvailability = counts
        previewLoans = [{ book_title: book.title, book: currentBook(book), status: "active",
            borrowed_at: Qt.formatDate(new Date(), "yyyy-MM-dd"), due_at: "待规则确认", returned_at: "" }].concat(previewLoans)
    }
    // 整个读者端内容区的浅灰背景。
    background: Rectangle { color: "#f5f6f8" }

    // 统一处理页面请求，pageName 是调用方传来的字符串，例如 "books"。
    // 导航按钮和首页的查询按钮都调用这里，避免各处重复写跳转逻辑。
    function openPage(pageName) {
        // 页面过渡时忽略重复点击，避免连续执行多个栈操作。
        if (readerStack.busy)
            return

        if (pageName !== "home" && pageName !== "books" && pageName !== "favorites" && pageName !== "loans") {
            placeholderTitle.text = pageName === "favorites" ? "我的收藏" : "我的借阅"
            placeholderDialog.open()
            return
        }

        // 主导航先清掉详情层，保留最底下的主页面。
        // Immediate 表示立即完成，避免随后 replace 与返回动画冲突。
        if (readerStack.depth > 1)
            readerStack.pop(readerStack.get(0), StackView.Immediate)

        // 点击当前主导航时不重新创建页面，保留原来的滚动和轮播状态。
        if (currentPage === pageName)
            return

        currentPage = pageName
        readerStack.replace(pageName === "home" ? indexComponent : pageName === "books" ? booksComponent : pageName === "favorites" ? favoritesComponent : loansComponent)
    }

    // 接收首页公告数据，在首页上方增加一个详情页，不销毁原首页。
    function openAnnouncement(announcement) {
        if (readerStack.busy || currentPage !== "home" || readerStack.depth !== 1)
            return

        // 左侧是详情页属性，右侧是首页数据中的字段。
        readerStack.push(announcementComponent, {
            announcementId: announcement.id,
            title: announcement.title,
            publishTime: announcement.time,
            bodyText: announcement.body
        })
    }

    // 增加详情页，保留原大厅的查询、分页和滚动状态。
    function openBook(book) {
        if (readerStack.busy || (currentPage !== "books" && currentPage !== "favorites" && currentPage !== "loans") || readerStack.depth !== 1)
            return
        readerStack.push(bookDetailComponent, { sourceBook: book, returnLabel: currentPage === "loans" ? "我的借阅" : currentPage === "favorites" ? "我的收藏" : "图书大厅" })
    }

    // 从上到下排列：固定导航栏 → 剩余空间中的页面容器。
    ColumnLayout {
        // 这里的 parent 是最外层 Page，布局填满整个读者端。
        anchors.fill: parent
        // 导航与下方内容之间不额外插入布局间距。
        spacing: 0
        // 创建 ReaderNavigation.qml 定义的导航组件。
        ReaderNavigation {
            Layout.fillWidth: true
            // 左边是导航组件的属性，右边是本文件根页面的属性。
            // 这是绑定：根页面状态改变时，导航选中样式自动更新。
            currentPage: readerHome.currentPage
            displayName: readerHome.displayName
            // 接收导航组件的 pageRequested 信号，再把标识交给 openPage。
            // 例如点击“图书大厅”：pageName 的值就是 "books"。
            onPageRequested: function(pageName) { readerHome.openPage(pageName) }
            // 接收头像菜单操作：profile / password / logout。
            // 退出交给 Main 清理会话，其余账户入口暂为占位。
            onAccountRequested: function(action) {
                if (action === "logout") {
                    readerHome.logoutRequested()
                    return
                }
                if (action === "profile") {
                    if (!readerStack.busy && readerStack.currentItem.objectName !== "profilePage")
                        readerStack.push(profileComponent)
                    return
                }
                placeholderTitle.text = action === "profile" ? "个人信息" : action === "password" ? "修改密码" : "退出登录"
                // 更新提示标题后，打开公共占位弹窗。
                placeholderDialog.open()
            }
        }
        // 页面容器：可以把它理解成一叠页面，只展示最上面的一页。
        // push 增加一页，pop 返回上一页，replace 替换顶部页面。
        StackView {
            // openPage() 通过这个 ID 找到页面容器。
            id: readerStack
            // 由外层 ColumnLayout 分配尺寸，占据导航栏之外的剩余空间。
            Layout.fillWidth: true
            Layout.fillHeight: true
            // 页面容器四周留 20 像素的布局边距。
            Layout.margins: 20
            // 初始化时根据首页模板创建页面，作为页面栈的第一项。
            initialItem: indexComponent
        }
    }
    // Component 是可供创建页面的模板，不会仅因声明就显示。
    // StackView 使用这个模板时，才创建里面的 ReaderIndexPage 实例。
    Component {
        id: indexComponent
        // 具体首页内容放在 ReaderIndexPage.qml，不写在主文件里。
        ReaderIndexPage {
            // 透明背景使外层读者端的浅灰底色能透出来。
            background: Rectangle { color: "transparent" }
            // 接收首页“查询图书”按钮的信号，复用相同的跳转方法。
            onBrowseBooksRequested: readerHome.openPage("books")
            // 首页发出完整公告数据，交给统一的详情打开方法。
            onAnnouncementRequested: function(announcement) {
                readerHome.openAnnouncement(announcement)
            }
        }
    }
    // 图书大厅模板，保留 ReaderBooksPage 已有的查询功能。
    Component {
        id: booksComponent
        ReaderBooksPage {
            onBookRequested: function(book) { readerHome.openBook(book) }
            // 覆盖该页面的背景：白色面板，圆角半径为 12。
            background: Rectangle { color: "white"; radius: 12 }
        }
    }
    Component {
        id: favoritesComponent
        MyFavoritesPage {
            favoriteStore: favoritesStore
            onBookRequested: function(book) { readerHome.openBook(book) }
        }
    }
    Component {
        id: loansComponent
        MyLoansPage {
            previewMode: readerHome.previewMode
            loans: readerHome.previewMode ? readerHome.previewLoans : []
            onBookRequested: function(book) { readerHome.openBook(book) }
        }
    }
    // 页面内容在 BookDetailPage 中绘制，这里只管理返回。
    Component {
        id: bookDetailComponent
        BookDetailPage {
            property var sourceBook: ({})
            book: readerHome.currentBook(sourceBook)
            favoriteStore: favoritesStore
            previewMode: readerHome.previewMode
            borrowed: readerHome.isBorrowed(book)
            onBorrowRequested: function(book) {
                readerHome.simulateBorrow(book)
            }
            onBackRequested: {
                if (!readerStack.busy && readerStack.depth > 1)
                    readerStack.pop()
            }
        }
    }

    Component {
        id: profileComponent
        ProfilePage {
            objectName: "profilePage"
            user: readerHome.currentUser
            previewMode: readerHome.previewMode
            onBackRequested: {
                if (!readerStack.busy && readerStack.depth > 1)
                    readerStack.pop()
            }
        }
    }

    // 公告详情模板：界面由 AnnouncementPage 绘制，这里只管理返回。
    Component {
        id: announcementComponent
        AnnouncementPage {
            onBackRequested: {
                if (!readerStack.busy && readerStack.depth > 1)
                    readerStack.pop()
            }
        }
    }

    // 骨架页面尚未实现，先明确提示，避免打开后出现空白。
    Dialog {
        id: placeholderDialog
        // 弹窗在父项中居中显示。
        anchors.centerIn: parent
        // 模态弹窗打开时，阻止对后方页面的交互。
        modal: true
        // 由 Dialog 提供标准“确定”按钮，点击后接受并关闭弹窗。
        standardButtons: Dialog.Ok
        ColumnLayout {
            // 标题由上方事件处理代码赋值；下方说明文字保持不变。
            Label { id: placeholderTitle; font.pixelSize: 18 }
            Label { text: "此功能尚未实现，当前仅预览读者端外观。" }
        }
    }
}
