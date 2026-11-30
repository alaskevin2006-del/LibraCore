import QtQuick          // Rectangle、Item、Text 等基础界面类型
import QtQuick.Controls // Button、Menu、MenuItem 等交互控件
import QtQuick.Layouts  // RowLayout 和 Layout 布局属性

// 只负责显示和发出信号；页面切换由 ReaderHome 处理。
Rectangle {
    // id 仅用于当前 QML 组件内部引用，不是外部访问用的属性。
    id: navigation
    // 默认期望高度；外部 RowLayout/ColumnLayout 可据此分配空间。
    implicitHeight: 64
    color: "white"
    // 输入：由 ReaderHome 绑定当前页面标识，用来控制文字和下划线。
    property string currentPage: "home"
    // 输入：账户按钮显示的名字，目前使用默认值，后续可绑定登录用户。
    property string displayName: "读者"
    // 输出：只通知外层“想打开哪个页面”，本组件不操作 StackView。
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
            text: "▥  LibraCore"
            font.pixelSize: 20
            font.bold: true
            flat: true
            onClicked: navigation.pageRequested("home")
        }

        // 第二层横向布局只管理四个导航按钮，按钮之间不留空隙。
        RowLayout {
            Layout.fillHeight: true
            spacing: 0
            // 平台首页：选中状态来自父页面，点击后向外发送页面标识。
            NavigationButton {
                Layout.fillHeight: true
                Layout.preferredWidth: 100
                text: "平台首页"
                selected: navigation.currentPage === "home"
                onClicked: navigation.pageRequested("home")
            }

            // 图书大厅：选中状态来自父页面，点击后向外发送页面标识。
            NavigationButton {
                Layout.fillHeight: true
                Layout.preferredWidth: 100
                text: "图书大厅"
                selected: navigation.currentPage === "books"
                onClicked: navigation.pageRequested("books")
            }

            // 我的收藏：选中状态来自父页面，点击后向外发送页面标识。
            NavigationButton {
                Layout.fillHeight: true
                Layout.preferredWidth: 100
                text: "我的收藏"
                selected: navigation.currentPage === "favorites"
                onClicked: navigation.pageRequested("favorites")
            }

            // 我的借阅：选中状态来自父页面，点击后向外发送页面标识。
            NavigationButton {
                Layout.fillHeight: true
                Layout.preferredWidth: 100
                text: "我的借阅"
                selected: navigation.currentPage === "loans"
                onClicked: navigation.pageRequested("loans")
            }
        }
        // 不绘制内容的弹性占位，把账户按钮推到最右侧。
        Item { Layout.fillWidth: true }
        Button {
            id: accountButton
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
    }
    // 顶栏底部的一像素分割线。
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#ebeef5" }
}
