// 允许内部 Component 明确引用外层 readerHome 等 ID。
pragma ComponentBehavior: Bound

import QtQuick          // Rectangle 等基础界面类型
import QtQuick.Controls // Page、StackView、Dialog、Label 等控件
import LibraCore.Network 1.0
import QtQuick.Layouts  // ColumnLayout 和 Layout 布局属性
// 导入公共组件所在的目录，使本文件能使用 ReaderNavigation。
import "../components"

// 读者端外壳：固定导航、页面栈和账户入口。
Page {
    // 本文件中用 readerHome 引用读者端根页面。
    id: readerHome
    font.family: "Microsoft YaHei"
    palette.window: "#f6f8f3"
    palette.windowText: "#203f36"
    palette.text: "#203f36"
    palette.base: "#fffefa"
    palette.button: "#eef3eb"
    palette.buttonText: "#305e4d"
    palette.highlight: "#305e4d"
    palette.highlightedText: "#fffefa"
    // 接收主窗口传入的用户资料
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
    // 保存借阅记录、分页进度和各类请求编号
    property var serverLoans: []
    property string loanRequest: ""
    property string copyRequest: ""
    property string borrowRequest: ""
    property var pendingBook: null
    property int loanPage: 1
    property int copyPage: 1
    property var collectedLoans: []
    property string loanMessage: ""
    // 通知详情页借阅成功
    signal borrowSucceeded(var bookId)
    readonly property bool borrowing: copyRequest !== "" || borrowRequest !== ""
    // 重置分页并加载我的借阅
    function loadLoans() {
        if (previewMode || loanRequest !== "") return
        loanMessage = ""
        detailRequests = ({})
        loanPage = 1
        collectedLoans = []
        requestLoanPage()
    }
    // 请求指定页的借阅记录
    function requestLoanPage() {
        loanRequest = ApiClient.request("GET", "/api/v1/me/loans", {page: loanPage, page_size: 100}, null, true)
    }
    // 处理借阅申请，区分预览和真实借阅
    function borrowBook(book) {
        if (previewMode) { simulateBorrow(book); return }
        if (borrowing) return
        loanMessage = ""
        pendingBook = book
        copyPage = 1
        requestCopies()
    }
    // 按图书编号分页查询实体副本
    function requestCopies() {
        copyRequest = ApiClient.request("GET", "/api/v1/books/" + encodeURIComponent(pendingBook.id) + "/copies",
            {page: copyPage, page_size: 100}, null, false)
    }
    // 接收借阅相关响应，按请求编号分派结果
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            let kind = id === readerHome.loanRequest ? "list" : id === readerHome.copyRequest ? "copies" : id === readerHome.borrowRequest ? "borrow" : ""
            if (!kind) return
            if (kind === "list") readerHome.loanRequest = ""
            if (kind === "copies") readerHome.copyRequest = ""
            if (kind === "borrow") readerHome.borrowRequest = ""
            // 处理登录过期和借阅失败
            if (result.status === 401) { readerHome.logoutRequested(); return }
            if (!result.ok) {
                if (result.code === "LOAN_LIMIT_REACHED")
                    readerHome.loanMessage = "您已超出最大借阅数量，若想借阅，请先还书"
                else if (result.code === "COPY_UNAVAILABLE")
                    readerHome.loanMessage = "该副本已不可借，请刷新后重试"
                else
                    readerHome.loanMessage = result.message
                return
            }
            // QVariantList reaches QML as a sequence, not a native JS Array.
            // Normalize the JSON boundary before array validation/find/concat.
            let body = null
            try {
                body = JSON.parse(JSON.stringify(result.body))
            } catch (error) {
                readerHome.loanMessage = "服务器响应格式错误：无法读取响应数据"
                return
            }
            // 借阅成功后刷新记录和库存，通知详情页
            if (kind === "borrow") {
                readerHome.loadLoans()
                readerHome.borrowSucceeded(readerHome.pendingBook.id)
                // 服务端重新查询库存，避免使用旧的列表数量。
                readerHome.refreshBookRequest = ApiClient.request("GET", "/api/v1/books/" + encodeURIComponent(readerHome.pendingBook.id), {}, null, false)
                return
            }
            if (!body || !Array.isArray(body.data) || !body.meta || !Number.isInteger(body.meta.total_pages)) {
                readerHome.loanMessage = "服务器响应格式错误"
                return
            }
            // 合并分页记录，查找可借副本
            if (kind === "list") {
                readerHome.collectedLoans = readerHome.collectedLoans.concat(body.data)
                if (readerHome.loanPage < body.meta.total_pages) { readerHome.loanPage++; readerHome.requestLoanPage() }
                else {
                    readerHome.serverLoans = readerHome.collectedLoans
                    readerHome.enrichLoans()
                }
            } else {
                let available = body.data.find(copy => copy.status === "available")
                // 提交所选副本的编号，创建借阅记录
                if (available) readerHome.borrowRequest = ApiClient.request("POST", "/api/v1/loans", {}, {copy_id: available.id}, true)
                else if (readerHome.copyPage < body.meta.total_pages) { readerHome.copyPage++; readerHome.requestCopies() }
                else readerHome.loanMessage = "暂无可借副本"
            }
        }
    }
    // Deduplicate lookups per refresh; stale responses cannot change a new list.
    property var detailRequests: ({})
    property var copyBooks: ({})
    property var loanBooks: ({})
    // 根据副本编号补全借阅记录的图书信息
    function enrichLoans() {
        detailRequests = ({})
        copyBooks = ({})
        loanBooks = ({})
        let copies = ({})
        for (let loan of serverLoans) {
            if (!loan.copy_id || copies[String(loan.copy_id)]) continue
            copies[String(loan.copy_id)] = true
            let id = ApiClient.request("GET", "/api/v1/copies/" + encodeURIComponent(loan.copy_id), {}, null, false)
            detailRequests[id] = {kind: "copy", copyId: String(loan.copy_id)}
        }
    }
    // 将查到的图书合并到借阅列表
    function applyLoanBooks() {
        serverLoans = serverLoans.map(function(loan) {
            let book = loanBooks[copyBooks[String(loan.copy_id)]]
            if (!book) return loan
            return Object.assign({}, loan, {book: book, book_id: book.id, book_title: book.title})
        })
    }
    // 接收副本和图书详情查询结果
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            let request = readerHome.detailRequests[id]
            if (!request) return
            delete readerHome.detailRequests[id]
            if (!result.ok || !result.body || !result.body.data) {
                readerHome.loanMessage = "借阅记录已加载，部分图书信息加载失败，请刷新重试"
                return
            }
            let data = JSON.parse(JSON.stringify(result.body.data))
            if (request.kind === "copy") {
                if (!data.book_id) {
                    readerHome.loanMessage = "副本响应缺少图书编号，请联系管理员"
                    return
                }
                let bookId = String(data.book_id)
                readerHome.copyBooks[request.copyId] = bookId
                if (readerHome.loanBooks[bookId]) { readerHome.applyLoanBooks(); return }
                // A null cache entry marks an in-flight lookup for this book.
                if (Object.prototype.hasOwnProperty.call(readerHome.loanBooks, bookId)) return
                readerHome.loanBooks[bookId] = null
                let bookRequest = ApiClient.request("GET", "/api/v1/books/" + encodeURIComponent(bookId), {}, null, false)
                readerHome.detailRequests[bookRequest] = {kind: "book", bookId: bookId}
            } else {
                if (!data.id || typeof data.title !== "string") {
                    readerHome.loanMessage = "图书响应缺少编号或书名，请联系管理员"
                    return
                }
                readerHome.loanBooks[request.bookId] = data
                readerHome.applyLoanBooks()
            }
        }
    }
    property string refreshBookRequest: ""
    property var refreshedBooks: ({})
    // 更新借阅后的图书库存缓存
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (id !== readerHome.refreshBookRequest) return
            readerHome.refreshBookRequest = ""
            if (result.ok && result.body && result.body.data) {
                let books = Object.assign({}, readerHome.refreshedBooks)
                books[String(result.body.data.id)] = result.body.data
                readerHome.refreshedBooks = books
            }
        }
    }
    // 进入读者端时加载借阅记录
    Component.onCompleted: loadLoans()
    // 向主窗口转发退出、改密和昵称变更信号
    signal logoutRequested()
    signal passwordChanged()
    signal nicknameSaved(string name)

    // 当前已打开的主页面标识，传给导航栏以显示选中状态。
    // 默认 home 对应平台首页；它只是字符串，不会自己切换页面。
    property string currentPage: "home"

    // 集中管理收藏列表和收藏操作
    QtObject {
        id: favoritesStore
        property var books: []
        property string requestId: ""
        readonly property bool refreshing: requestId !== ""
        property string refreshError: ""
        property int page: 1
        property var pending: []
        property string operation: ""
        property string targetId: ""
        // 通知详情页收藏状态已变更
        signal favoriteChanged(string bookId, bool added)
        readonly property string endpoint: "/api/v1/me/favorites"

        // 首次打开时加载收藏
        Component.onCompleted: refresh()
        // 重置收藏分页并刷新列表
        function refresh() {
            if (readerHome.previewMode || refreshing) return
            refreshError = ""
            page = 1
            pending = []
            operation = "GET"
            requestPage()
        }
        // 请求下一批收藏数据
        function requestPage() {
            requestId = ApiClient.request("GET", endpoint, {page: page, page_size: 100}, null, true)
        }
        // 判断图书是否已收藏
        function contains(book) {
            return book && book.id !== undefined && books.some(item => String(item.id) === String(book.id))
        }
        // 添加或取消收藏
        function toggle(book) {
            if (refreshing || !book || book.id === undefined || book.id === null) return
            targetId = String(book.id)
            const remove = contains(book)
            if (readerHome.previewMode) {
                books = remove ? books.filter(item => String(item.id) !== targetId)
                               : [Object.assign({}, book)].concat(books)
                favoriteChanged(targetId, !remove)
                return
            }
            refreshError = ""
            operation = remove ? "DELETE" : "POST"
            requestId = ApiClient.request(operation, remove ? endpoint + "/" + encodeURIComponent(targetId) : endpoint,
                                          {}, remove ? null : {book_id: targetId}, true)
        }
        // 处理收藏接口返回的列表和操作结果
        function finish(result) {
            requestId = ""
            if (!result.ok) {
                refreshError = (operation === "GET" ? "加载收藏失败，请到我的收藏刷新。"
                                : "收藏操作失败，请重试。") + (result.message || "")
                return
            }
            if (operation === "DELETE") {
                books = books.filter(item => String(item.id) !== targetId)
                favoriteChanged(targetId, false)
                return
            }
            // 与借阅列表一致，将 Qt 返回的 QVariantList 转成原生 JS 数组后再校验和拼接。
            const body = result.body ? JSON.parse(JSON.stringify(result.body)) : null
            if (operation === "POST") {
                if (!body || !body.data || String(body.data.id) !== targetId) {
                    refresh()
                    return
                }
                books = [body.data].concat(books.filter(item => String(item.id) !== targetId))
                favoriteChanged(targetId, true)
            } else {
                if (!body || !Array.isArray(body.data) || !body.meta || !Number.isInteger(body.meta.total_pages)) {
                    refreshError = "收藏列表格式异常，请重新刷新。"
                    return
                }
                pending = pending.concat(body.data)
                if (page < body.meta.total_pages) {
                    page++
                    requestPage()
                    return
                }
                books = pending
                pending = []
            }
            const updates = Object.assign({}, readerHome.refreshedBooks)
            for (const book of books) updates[String(book.id)] = book
            readerHome.refreshedBooks = updates
        }
        // 监听当前收藏请求的完成信号
        property Connections responses: Connections {
            target: ApiClient
            function onRequestFinished(id, result) {
                if (favoritesStore.refreshing && id === favoritesStore.requestId)
                    favoritesStore.finish(result)
            }
        }
    }
    // 判断当前用户是否已借阅这本书
    function isBorrowed(book) {
        return (previewMode ? previewLoans : serverLoans).some(loan => loan.status === "active" && String(loan.book_id || (loan.book && loan.book.id)) === String(book.id))
    }
    // 按图书 ID 保存模拟库存。重新赋值整个对象，让 QML 通知页面更新。
    property var previewAvailability: ({})
    // 获取包含最新库存的图书信息
    function currentBook(book) {
        if (!previewMode) return refreshedBooks[String(book.id)] || book
        if (previewAvailability[String(book.id)] === undefined) return book
        let copy = Object.assign({}, book)
        copy.available_copies = previewAvailability[String(book.id)]
        return copy
    }
    // 预览模式下模拟借阅
    function simulateBorrow(book) {
        let current = currentBook(book)
        if (!previewMode || isBorrowed(book) || !(Number(current.available_copies) > 0)) return
        let counts = Object.assign({}, previewAvailability)
        counts[String(book.id)] = Number(current.available_copies) - 1
        previewAvailability = counts
        previewLoans = [{ book_title: book.title, book: currentBook(book), status: "active",
            borrowed_at: Qt.formatDate(new Date(), "yyyy-MM-dd"), due_at: "待规则确认", returned_at: "" }].concat(previewLoans)
        borrowSucceeded(book.id)
    }
    // 整个读者端内容区的浅灰背景。
    background: Rectangle { color: "#f6f8f3" }

    // 统一处理页面请求，pageName 是调用方传来的字符串，例如 "books"。
    // 导航按钮和首页的查询按钮都调用这里，避免各处重复写跳转逻辑。
    // 根据导航项切换主页面
    function openPage(pageName) {
        // 页面过渡时忽略重复点击，避免连续执行多个栈操作。
        if (readerStack.busy || borrowing)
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

        if (pageName === "loans") loadLoans()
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
            // 接收头像菜单操作。
            enabled: !(readerStack.currentItem instanceof ChangePasswordPage && readerStack.currentItem.saving)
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
                if ((action === "nickname" || action === "password") && !readerStack.busy) {
                    const editNickname = action === "nickname"
                    if (readerStack.currentItem instanceof ChangePasswordPage
                            && readerStack.currentItem.nicknameMode === editNickname) return
                    readerStack.push(accountEditComponent, {
                        nicknameMode: editNickname,
                        initialNickname: editNickname ? readerHome.displayName : ""
                    })
                }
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
    // 账户设置页：处理昵称保存、改密和返回
    Component {
        id: accountEditComponent
        ChangePasswordPage {
            previewMode: readerHome.previewMode
            onBackRequested: readerStack.pop()
            onNicknameSaved: function(name) {
                readerHome.nicknameSaved(name)
                readerStack.pop()
            }
            onPasswordChanged: readerHome.passwordChanged()
        }
    }
    // StackView 使用这个模板时，才创建里面的 ReaderIndexPage 实例。
    // 读者首页：打开图书查询或公告详情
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
    // 图书查询页：刷新库存缓存或打开图书详情
    Component {
        id: booksComponent
        ReaderBooksPage {
            onRefreshRequested: readerHome.refreshedBooks = ({})
            onBookRequested: function(book) { readerHome.openBook(book) }
            // 覆盖该页面的背景：白色面板，圆角半径为 12。
            background: Rectangle { color: "#fffefa"; radius: 12 }
        }
    }
    // 我的收藏页：共享收藏数据并响应图书点击
    Component {
        id: favoritesComponent
        MyFavoritesPage {
            favoriteStore: favoritesStore
            onBookRequested: function(book) { readerHome.openBook(book) }
        }
    }
    // 我的借阅页：显示记录并响应刷新和详情请求
    Component {
        id: loansComponent
        MyLoansPage {
            previewMode: readerHome.previewMode
            loans: readerHome.previewMode ? readerHome.previewLoans : readerHome.serverLoans
            loading: readerHome.loanRequest !== ""
            message: readerHome.loanMessage
            onRefreshRequested: readerHome.loadLoans()
            onBookRequested: function(book) { readerHome.openBook(book) }
        }
    }
    // 页面内容在 BookDetailPage 中绘制，这里只管理返回。
    // 图书详情页：绑定借阅状态、收藏和提示消息
    Component {
        id: bookDetailComponent
        BookDetailPage {
            id: bookDetail
            property var sourceBook: ({})
            book: readerHome.currentBook(sourceBook)
            favoriteStore: favoritesStore
            previewMode: readerHome.previewMode
            borrowed: readerHome.isBorrowed(book)
            borrowing: readerHome.borrowing
            message: readerHome.loanMessage
            // 仅为当前图书显示借阅成功提示
            Connections {
                target: readerHome
                function onBorrowSucceeded(bookId) {
                    if (String(bookDetail.sourceBook.id) === String(bookId))
                        bookDetail.showBorrowSuccess()
                }
            }
            // 接收详情页的借阅请求
            onBorrowRequested: function(book) {
                readerHome.borrowBook(book)
            }
            onBackRequested: {
                if (!readerStack.busy && readerStack.depth > 1)
                    readerStack.pop()
            }
        }
    }

    // 个人资料页：显示当前用户并处理返回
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
    // 公告详情页：显示公告并处理返回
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
