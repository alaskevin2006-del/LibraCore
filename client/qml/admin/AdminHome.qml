pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../reader"

// 导航与页面容器，继续复用已扩展的 ReaderNavigation
Page {
    id: adminHome
    signal logoutRequested()
    property string currentSection: "home"
    property string initialLoanReaderId: ""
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
        initialLoanReaderId = ""
        currentSection = section
    }
    function openReaderLoans(readerId) {
        if (childSaving) return
        initialLoanReaderId = readerId
        currentSection = "loans"
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        ReaderNavigation {
            Layout.fillWidth: true
            currentPage: adminHome.currentSection
            displayName: "管理员"
            showAccountMenu: true
            onAccountRequested: function(action) { if(action==="logout") adminHome.logoutRequested(); else adminHome.openPage(action) }
            enabled: !adminHome.childSaving
            navigationItems: [
                { key: "home", label: "管理首页" },
                { key: "books", label: "图书管理" },
                { key: "readers", label: "读者管理" },
                { key: "loans", label: "借阅管理" },
                { key: "csv", label: "CSV 导入" },
                { key: "announcements", label: "公告管理" }
            ]
            onPageRequested: function(section) { adminHome.openPage(section) }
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
                if (adminHome.currentSection === "csv") return csvComponent
                if (adminHome.currentSection === "profile") return profileComponent
                if (adminHome.currentSection === "password") return passwordComponent
                if (adminHome.currentSection === "announcements") return announcementsComponent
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
            onLoansRequested: function(readerId) { adminHome.openReaderLoans(readerId) }
        }
    }
    Component {
        id: loansComponent
        AdminLoansPage {
            initialReaderId: adminHome.initialLoanReaderId
            background: Rectangle { color: "white"; radius: 12 }
        }
    }
    Component {
        id: csvComponent
        AdminCsvImportPage { background: Rectangle { color: "white"; radius: 12 } }
    }
    Component { id:profileComponent; ProfilePage { onBackRequested:adminHome.openPage("home") } }
    Component { id:passwordComponent; ChangePasswordPage { onBackRequested:adminHome.openPage("home"); onPasswordChanged:adminHome.logoutRequested() } }
    Component { id:announcementsComponent; AdminAnnouncementsPage {} }
}
