pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

// 导航与页面容器，继续复用已扩展的 ReaderNavigation
Page {
    signal logoutRequested()
    id: adminHome
    // 通知主窗口退出登录
    signal logoutRequested()
    property string currentSection: "home"
    readonly property var activePage: pageLoader.item
    readonly property bool childSaving: activePage ? Boolean(activePage.saving) : false
    background: Rectangle { color: "#f5f6f8" }
    palette.window: "#f5f6f8"
    palette.windowText: "#303133"
    palette.base: "white"
    palette.text: "#303133"
    palette.button: "#f5f7fa"
    palette.buttonText: "#303133"
    palette.highlight: "#409eff"
    palette.highlightedText: "white"

    function openPage(section) {
        if (childSaving || section === currentSection) return
        currentSection = section
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        ReaderNavigation {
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
            onPageRequested: function(section) { adminHome.openPage(section) }
            // 处理退出登录请求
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
        Loader {
            id: pageLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            sourceComponent: {
                if (adminHome.currentSection === "books") return booksComponent
                if (adminHome.currentSection === "readers") return readersComponent
                if (adminHome.currentSection === "loans") return loansComponent
                return homeComponent
            }
        }
    }
    Component {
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
