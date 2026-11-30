pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

// 管理员端的导航与页面容器
Page {
    id: adminHome

    property string currentSection: "home"

    // 获取当前页面及其提交状态
    readonly property var activePage: pageLoader.item
    readonly property bool childSaving:
        activePage ? Boolean(activePage.saving) : false

    // 与读者端保持相同的背景
    background: Rectangle {
        color: "#f5f6f8"
    }

    // 统一浅色界面，避免深色文字与背景冲突
    palette.window: "#f5f6f8"
    palette.windowText: "#303133"
    palette.base: "#ffffff"
    palette.text: "#303133"
    palette.button: "#f5f7fa"
    palette.buttonText: "#303133"
    palette.highlight: "#409eff"
    palette.highlightedText: "#ffffff"

    // 统一处理页面切换
    function openPage(pageName) {
        if (childSaving)
            return

        currentSection = pageName
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // 复用 dhw 的公共导航组件
        ReaderNavigation {
            Layout.fillWidth: true

            currentPage: adminHome.currentSection
            displayName: "管理员"
            showAccountMenu: false

            enabled: !adminHome.childSaving

            navigationItems: [
                { key: "home", label: "管理首页" },
                { key: "books", label: "图书管理" },
                { key: "readers", label: "读者管理" },
                { key: "loans", label: "借阅管理" }
            ]

            onPageRequested: function(pageName) {
                adminHome.openPage(pageName)
            }
        }

        // 根据导航状态加载对应页面
        Loader {
            id: pageLoader

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20

            sourceComponent: {
                if (adminHome.currentSection === "books")
                    return booksComponent

                if (adminHome.currentSection === "readers")
                    return readersComponent

                if (adminHome.currentSection === "loans")
                    return loansComponent

                return homeComponent
            }
        }
    }

    // 管理员首页
    Component {
        id: homeComponent

        AdminIndexPage {
            onSectionRequested: function(section) {
                adminHome.openPage(section)
            }
        }
    }

    // 图书管理
    Component {
        id: booksComponent

        AdminBooksPage {
            background: Rectangle {
                color: "white"
                radius: 12
            }
        }
    }

    // 读者管理
    Component {
        id: readersComponent

        AdminReadersPage {
            background: Rectangle {
                color: "white"
                radius: 12
            }
        }
    }

    // 借阅管理
    Component {
        id: loansComponent

        AdminLoansPage {
            background: Rectangle {
                color: "white"
                radius: 12
            }
        }
    }
}