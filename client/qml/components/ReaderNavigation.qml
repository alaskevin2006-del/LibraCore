import QtQuick          // Rectangle、Item、Text 等基础界面类型
import QtQuick.Controls // Button、Menu、MenuItem 等交互控件
import QtQuick.Layouts  // RowLayout 和 Layout 布局属性

// 只负责显示和发出信号；页面切换由 ReaderHome 处理。
Rectangle {
    // id 仅用于当前 QML 组件内部引用，不是外部访问用的属性。
    id: navigation
    // 默认期望高度；外部 RowLayout/ColumnLayout 可据此分配空间。
    implicitHeight: 64
    // 管理端沿用原样式，仅由读者端显式启用。
    property bool shuqiStyle: false
    color: shuqiStyle ? "#23483e" : "white"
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
    signal pageRequested(string pageName)
    // 输出：profile / password / logout，由外层决定如何处理。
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
            // 保留原按钮的隐式宽度和点击区域，只替换读者端的绘制内容。
            text: "▥  LibraCore"
            Accessible.name: navigation.shuqiStyle ? "书栖" : text
            Binding {
                target: brandButton.contentItem
                property: "opacity"
                value: 0
                when: navigation.shuqiStyle
            }
            Row {
                visible: navigation.shuqiStyle
                anchors.verticalCenter: parent.verticalCenter
                x: brandButton.leftPadding
                spacing: 8
                Image {
                    width: 30
                    height: 32
                    source: navigation.shuqiStyle ? "data:image/svg+xml," + encodeURIComponent(
                        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 36" fill="none" stroke="#fff9e9" stroke-width="1.8" stroke-linejoin="round">' +
                        '<path d="M18 33Q11 27 2 27V11Q10 11 18 17Q26 11 34 11V27Q25 27 18 33ZM18 17V33"/>' +
                        '<path d="M6 16Q11 16 15 20M30 16Q25 16 21 20" stroke="#aacbb4"/>' +
                        '<path d="M18 13Q17 3 29 2Q28 12 18 13M15 12Q7 11 7 5Q15 5 15 12" fill="#e3c58d" stroke="none"/></svg>') : ""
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
                delegate: Button {
                    id: navButton
                    // 接收 Repeater 当前这条数据，如 { key: "books", label: "图书大厅" }。
                    required property var modelData
                    // 由父 RowLayout 管理尺寸，避免同时用 anchors 定位这个按钮。
                    Layout.fillHeight: true
                    // 期望宽度为 100，不代表任何窗口尺寸下都强制固定为 100。
                    Layout.preferredWidth: 100
                    text: modelData.label
                    font.pixelSize: navigation.shuqiStyle ? 15 : 14
                    // 替换按钮默认内容，用自己的 Text 实现居中和选中颜色。
                    contentItem: Text {
                        text: navButton.text
                        font: navButton.font
                        readonly property bool selected: navigation.currentPage === navButton.modelData.key
                        // 属性绑定会随 currentPage 自动更新，不需要手动刷新。
                        color: navigation.shuqiStyle ? (selected ? "#fff9e9" : "#d9e6dc")
                                                     : (selected ? "#409eff" : "#606266")
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    // 替换按钮默认背景：选中时显示底部指示线。
                    background: Rectangle {
                        color: navButton.hovered ? (navigation.shuqiStyle ? "#305e4d" : "#f5f7fa") : "transparent"
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 2
                            color: navigation.shuqiStyle ? "#e3c58d" : "#409eff"
                            visible: navigation.currentPage === navButton.modelData.key
                        }
                    }
                    // 发出信号；外层通过 onPageRequested 接收页面标识。
                    onClicked: navigation.pageRequested(modelData.key)
                }
            }
        }
        // 不绘制内容的弹性占位，把账户按钮推到最右侧。
        Item { Layout.fillWidth: true }
        Button {
            id: accountButton
            Binding {
                target: accountButton.contentItem
                property: "color"
                value: "#eaf0e5"
                when: navigation.shuqiStyle
            }
            visible: navigation.showAccountMenu
            text: navigation.displayName + "  ▾"
            flat: true
            // popup() 打开菜单；y 属性把菜单放在账户按钮下方。
            onClicked: accountMenu.popup()
            Menu {
                id: accountMenu
                y: accountButton.height
                MenuItem {
                    text: "个人信息"
                    onTriggered: navigation.accountRequested("profile")
                }
                MenuItem {
                    text: "修改密码"
                    onTriggered: navigation.accountRequested("password")
                }
                // 分隔一般账户操作和退出操作。
                MenuSeparator {}
                MenuItem {
                    text: "退出登录"
                    onTriggered: navigation.accountRequested("logout")
                }
            }
        }
        // 账户功能未接入时，仅显示当前身份
        Label {
            visible: !navigation.showAccountMenu
            text: navigation.displayName
            color: navigation.shuqiStyle ? "#eaf0e5" : "#606266"
            font.pixelSize: 14
        }
    }
    // 顶栏底部的一像素分割线。
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: navigation.shuqiStyle ? "#1e4037" : "#ebeef5" }
}
