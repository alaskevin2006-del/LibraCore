pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: admin_home
    font.family: "Microsoft YaHei"
    signal logoutRequested()
    property string now_section: "home"
    readonly property var now_page: page_loader.item
    readonly property bool page_saving: now_page ? Boolean(now_page.saving) : false
    background: Rectangle { color: "#f6f8f3" }
    palette.window: "#f6f8f3"
    palette.windowText: "#203f36"
    palette.base: "#fffefa"
    palette.text: "#203f36"
    palette.button: "#eef3eb"
    palette.buttonText: "#305e4d"
    palette.highlight: "#305e4d"
    palette.highlightedText: "#fffefa"

    function open_page(section) {
        if (page_saving || section === now_section) return
        now_section = section
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        ReaderNavigation {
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
            onPageRequested: function(section) { admin_home.open_page(section) }
            onAccountRequested: function(action) {
                if (action === "logout" && !admin_home.page_saving) {
                    admin_home.logoutRequested()
                }
            }
        }

        Loader {
            id: page_loader
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            sourceComponent: {
                if (admin_home.now_section === "books") return book_part
                if (admin_home.now_section === "readers") return reader_part
                if (admin_home.now_section === "loans") return loan_part
                return home_part
            }
        }
    }
    Component {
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
