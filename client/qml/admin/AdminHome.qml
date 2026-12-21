pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: admin_home
    font.family: "Microsoft YaHei"
    signal logoutRequested()
    property string now_section: "home" // 当前选中的栏目，最开始在“管理首页”页面
    readonly property var now_page: page_loader.item // Loader 加载出来的对象（即当前页面），通过 pageLoader.item 拿到
    readonly property bool page_saving: now_page ? Boolean(now_page.saving) : false // 是否在保存，保存时不能切换页面
    background: Rectangle { color: "#f6f8f3" }
    palette.window: "#f6f8f3"
    palette.windowText: "#203f36"
    palette.base: "#fffefa"
    palette.text: "#203f36"
    palette.button: "#eef3eb"
    palette.buttonText: "#305e4d"
    palette.highlight: "#305e4d"
    palette.highlightedText: "#fffefa"

    function open_page(section) { // 页面切换
        if (page_saving || section === now_section) return
        now_section = section // 更新 now_section，Loader 的 sourceComponent 重新求值
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        ReaderNavigation { // 导航条
            Layout.fillWidth: true
            currentPage: admin_home.now_section
            displayName: "管理员"
            showAccountMenu: true
            logoutOnly: true
            enabled: !admin_home.page_saving
            navigationItems: [
                { key: "home", label: "管理首页" },
                { key: "books", label: "图书管理" },
                { key: "readers", label: "读者管理" },
                { key: "loans", label: "借阅管理" }
            ]
            // section 收到 "readers"，传给 openPage()
            onPageRequested: function(section) { admin_home.open_page(section) }
            onAccountRequested: function(action) {
                if (action === "logout" && !admin_home.page_saving) {
                    admin_home.logoutRequested()
                }
            }
        }

        Loader { // 切换页面,currentsection变化才创建新页面，component作为模版传给Loader来实例化
            id: page_loader
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            sourceComponent: { // 绑定
                if (admin_home.now_section === "books") return book_part
                if (admin_home.now_section === "readers") return reader_part
                if (admin_home.now_section === "loans") return loan_part
                return home_part
            }
        }
    }
    Component { // 定义模版（怎么创建一页）
        id: home_part
        AdminStart {
            onGo_section: function(section) { admin_home.open_page(section) }
        }
    }
    Component {
        id: book_part
        BookPage { background: Rectangle { color: "#fffefa"; radius: 12 } }
    }
    Component {
        id: reader_part
        ReaderPage {
            background: Rectangle { color: "#fffefa"; radius: 12 }
        }
    }
    Component {
        id: loan_part
        LoanPage {
            background: Rectangle { color: "#fffefa"; radius: 12 }
        }
    }
}
