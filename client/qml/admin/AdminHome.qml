pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

<<<<<<< HEAD
Page { // 管理员首页与两个业务页面的导航容器。
    id: adminHome // 导航状态所属对象。
    signal logoutRequested()
    property string currentSection: "home" // home、books、readers 对应首页、图书、读者。
    readonly property var activePage: pageLoader.item // Loader 可加载不同页面，用动态类型访问公共 saving 属性。
    readonly property bool childSaving: activePage ? Boolean(activePage.saving) : false // 写请求期间禁止在此导航销毁业务页面。

    ColumnLayout { // 纵向安排导航与内容。
        anchors.fill: parent // 占满页面。
        anchors.margins: 15 // 页面边距。
        spacing: 10 // 控件间距。
        Flow { // 窄窗口下导航可自动换行。
            Layout.fillWidth: true // 导航占满宽度。
            spacing: 8 // 按钮间隔。
            enabled: !adminHome.childSaving // 提交未结束时保留页面和响应处理器。
            Button { text: "退出登录"; onClicked: adminHome.logoutRequested() }
            Button { text: "管理员首页"; onClicked: adminHome.currentSection = "home" } // 返回欢迎页。
            Button { text: "图书管理"; onClicked: adminHome.currentSection = "books" } // 打开现有图书 CRUD。
            Button { text: "读者管理"; onClicked: adminHome.currentSection = "readers" } // 打开新读者 CRUD。
        } // 导航结束。
        Loader { // 只实例化当前业务页面。
            id: pageLoader // 提供当前页面实例。
            Layout.fillWidth: true // 内容占满宽度。
            Layout.fillHeight: true // 内容占用剩余高度。
            sourceComponent: adminHome.currentSection === "books" ? booksComponent : adminHome.currentSection === "readers" ? readersComponent : homeComponent // 根据状态选择页面模板。
        } // 页面加载器结束。
    } // 页面布局结束。

    Component { // 首页模板。
        id: homeComponent // 默认欢迎页。
        Item { // 普通内容容器。
            property bool saving: false // 首页没有写请求，允许导航。
            ColumnLayout { // 居中显示欢迎文字和说明。
                anchors.centerIn: parent // 在可用内容区居中。
                width: parent.width // 使用可用宽度。
                spacing: 20 // 文字间距。
                Label { text: "欢迎进入管理员端"; font.pixelSize: 28; Layout.alignment: Qt.AlignHCenter } // 欢迎标题。
                Label { text: "通过上方入口管理图书与读者；写操作需要管理员登录。"; Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap } // 解释功能及公共登录依赖。
            } // 欢迎内容结束。
        } // 首页内容结束。
    } // 首页模板结束。
    Component { id: booksComponent; AdminBooksPage {} } // 复用图书页面，不修改其网络层。
    Component { id: readersComponent; AdminReadersPage {} } // 读者页面由 CMake 注册到同一模块。
} // 管理员导航页面结束。
=======
// 导航与页面容器，继续复用已扩展的 ReaderNavigation
Page {
    id: adminHome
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
            showAccountMenu: false
            enabled: !adminHome.childSaving
            navigationItems: [
                { key: "home", label: "管理首页" },
                { key: "books", label: "图书管理" },
                { key: "readers", label: "读者管理" },
                { key: "loans", label: "借阅管理" },
                { key: "csv", label: "CSV 导入" }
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
}
>>>>>>> 553bdba861ab85603c4298b69ced19b04fa00239
