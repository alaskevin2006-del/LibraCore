pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: adminHome
    signal logoutRequested()
    property string currentSection: "home" // 当前选中的栏目，最开始在“管理首页”页面
    readonly property var activePage: pageLoader.item // Loader 加载出来的对象（即当前页面），通过 pageLoader.item 拿到
    readonly property bool childSaving: activePage ? Boolean(activePage.saving) : false //是否在保存，保存时不能切换页面
    background: Rectangle { color: "#f5f6f8" }
    palette.window: "#f5f6f8"
    palette.windowText: "#303133"
    palette.base: "white"
    palette.text: "#303133"
    palette.button: "#f5f7fa"
    palette.buttonText: "#303133"
    palette.highlight: "#409eff"
    palette.highlightedText: "white"

    function openPage(section) { // 页面切换
        if (childSaving || section === currentSection) return
        currentSection = section // 更新 currentSection，触发 Loader 的 sourceComponent 重新求值
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        ReaderNavigation { // 导航条
            Layout.fillWidth: true
            currentPage: adminHome.currentSection
            displayName: "管理员"
            showAccountMenu: true
            enabled: !adminHome.childSaving
            navigationItems: [
                { key: "home", label: "管理首页" },
                { key: "books", label: "图书管理" },
                { key: "readers", label: "读者管理" },
                { key: "loans", label: "借阅管理" }
            ]
            // section 收到 "readers"，传给 openPage()
            onPageRequested: function(section) { adminHome.openPage(section) }
            onAccountRequested: function(action) {
                if (action === "logout" && !adminHome.childSaving) {
                    adminHome.logoutRequested()
                }
            }
        }

        Button {
            text: "退出登录"
            enabled: !adminHome.childSaving
            onClicked: adminHome.logoutRequested()
        }
        Loader { // 切换页面,currentsection变化才创建新页面，component作为模版传给Loader来实例化
            id: pageLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            sourceComponent: { // 绑定
                if (adminHome.currentSection === "books") return booksComponent
                if (adminHome.currentSection === "readers") return readersComponent
                if (adminHome.currentSection === "loans") return loansComponent
                return homeComponent
            }
        }
    }
    Component { // 定义模版（怎么创建一页）
        id: homeComponent
        AdminIndexPage {
            onSectionRequested: function(section) { adminHome.openPage(section) }
        }
    }
    Component {
        id: booksComponent
        AdminBooksPage { background: Rectangle { color: "white"; radius: 12 } }
    }
    Component {
        id: readersComponent
        AdminReadersPage {
            background: Rectangle { color: "white"; radius: 12 }
        }
    }
    Component {
        id: loansComponent
        AdminLoansPage {
            background: Rectangle { color: "white"; radius: 12 }
        }
    }
}
