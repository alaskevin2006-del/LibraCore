import QtQuick.Controls.Basic as Basic
import QtQuick          // Rectangle、Item、Text 等基础界面类型
import QtQuick.Controls // Button、Menu、MenuItem 等交互控件
import QtQuick.Layouts  // RowLayout 和 Layout 布局属性

// 显示两端的导航菜单，把点击交给当前页面处理。
Rectangle {
    // id 仅用于当前 QML 组件内部引用，不是外部访问用的属性。
    id: navigation
    component AccountMenu: Basic.Menu {
        width: 166
        padding: 6
        background: Rectangle {
            color: "#23483e"
            radius: 10
            border.color: "#41695a"
        }
    }
    component AccountOption: Basic.MenuItem {
        id: option
        implicitHeight: 38
        leftPadding: 14
        hoverEnabled: true
        contentItem: Label {
            text: option.text
            color: "#f5faf5"
            font.pixelSize: 14
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: option.down ? "#193a30" : option.highlighted || option.hovered ? "#386552" : "transparent"
        }
    }
    // 默认期望高度；外部 RowLayout/ColumnLayout 可据此分配空间。
    implicitHeight: 64
    // 管理端和读者端共用书栖导航。
    color: "#23483e"
    // 输入：由 ReaderHome 绑定当前页面标识，用来控制文字和下划线。
    property string currentPage: "home"
    // 输入：账户按钮显示的名字，目前使用默认值，后续可绑定登录用户。
    property string displayName: "读者"
    // 输出：只通知外层“想打开哪个页面”，本组件不操作 StackView。

    // 导航菜单，默认使用读者端菜单
    property var navigationItems: [
        { key: "home", label: "平台首页" },
        { key: "books", label: "图书大厅" },
        { key: "favorites", label: "我的收藏" },
        { key: "loans", label: "我的借阅" }
    ]

    // 是否显示账户操作菜单
    property bool showAccountMenu: true
    property bool logoutOnly: false
    // 转发页面切换和账户操作
    signal pageRequested(string pageName)
    // 输出：profile / nickname / password / logout，由外层决定如何处理。
    signal accountRequested(string action)

    // 第一层横向布局：品牌 → 导航按钮组 → 弹性空白 → 账户菜单。
    RowLayout {
        // 外层是普通 Rectangle，所以用 anchors 填满它。
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        spacing: 24

        // 品牌也作为按钮，点击时请求回到首页。
        Button {
            id: brandButton
            // 保留原按钮的隐式宽度和点击区域，显示书栖图标和文字。
            text: "▥  LibraCore"
            Accessible.name: "书栖"
            Binding {
                target: brandButton.contentItem
                property: "opacity"
                value: 0
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                x: brandButton.leftPadding
                spacing: 8
                Image {
                    width: 30
                    height: 32
                    source: "data:image/svg+xml," + encodeURIComponent(
                        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 36" fill="none" stroke="#fff9e9" stroke-width="1.8" stroke-linejoin="round">' +
                        '<path d="M18 33Q11 27 2 27V11Q10 11 18 17Q26 11 34 11V27Q25 27 18 33ZM18 17V33"/>' +
                        '<path d="M6 16Q11 16 15 20M30 16Q25 16 21 20" stroke="#aacbb4"/>' +
                        '<path d="M18 13Q17 3 29 2Q28 12 18 13M15 12Q7 11 7 5Q15 5 15 12" fill="#e3c58d" stroke="none"/></svg>')
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "书栖"
                    color: "#fff9e9"
                    font.family: "SimSun"
                    font.pixelSize: 25
                    font.letterSpacing: 3
                    font.bold: true
                }
            }
            font.pixelSize: 20
            font.bold: true
            flat: true
            onClicked: navigation.pageRequested("home")
        }

        // 第二层横向布局只管理四个导航按钮，按钮之间不留空隙。
        RowLayout {
            Layout.fillHeight: true
            spacing: 0
            // 遍历 model，每条数据创建一个 delegate 按钮。
            Repeater {
                model: navigation.navigationItems
                delegate: NavigationButton {
                    required property var modelData
                    Layout.fillHeight: true
                    Layout.preferredWidth: 100
                    text: modelData.label
                    selected: navigation.currentPage === modelData.key
                    onClicked: navigation.pageRequested(modelData.key)
                }
            }
        }
        // 不绘制内容的弹性占位，把账户按钮推到最右侧。
        Item { Layout.fillWidth: true }
        // 点击用户名打开账户菜单
        Button {
            id: accountButton
            Binding {
                target: accountButton.contentItem
                property: "color"
                value: "#eaf0e5"
            }
            visible: navigation.showAccountMenu
            text: navigation.displayName + "  ▾"
            flat: true
            onClicked: {
                const menu = navigation.logoutOnly ? logoutMenu : accountMenu
                menu.popup(accountButton, accountButton.width - menu.width, accountButton.height + 4)
            }
            // 显示仅含退出操作的菜单
            AccountMenu {
                id: logoutMenu
                AccountOption {
                    text: "退出登录"
                    onTriggered: navigation.accountRequested("logout")
                }
            }
            // 显示个人资料、昵称、密码和退出选项
            AccountMenu {
                id: accountMenu

                AccountOption {
                    text: "个人信息"
                    onTriggered: navigation.accountRequested("profile")
                }
                AccountOption {
                    text: "修改昵称"
                    onTriggered: navigation.accountRequested("nickname")
                }
                AccountOption {
                    text: "修改密码"
                    onTriggered: navigation.accountRequested("password")
                }
                // 分隔一般账户操作和退出操作。
                Basic.MenuSeparator {
                    padding: 5
                    contentItem: Rectangle { implicitHeight: 1; color: "#547568" }
                }
                AccountOption {
                    text: "退出登录"
                    onTriggered: navigation.accountRequested("logout")
                }
            }
        }
        // 账户功能未接入时，仅显示当前身份
        Label {
            visible: !navigation.showAccountMenu
            text: navigation.displayName
            color: "#eaf0e5"
            font.pixelSize: 14
        }
    }
    // 顶栏底部的一像素分割线。
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#1e4037" }
}
