import QtQuick
import QtQuick.Controls.Basic
import LibraCore.Network 1.0
import "reader"
import "admin"
import "auth"
import "components"

// 创建应用主窗口
ApplicationWindow {
    id: window
    width: 1000
    height: 700
    minimumWidth: 900
    minimumHeight: 500
    visibility: Window.Maximized
    title: "书栖 图书馆管理系统"
    // 会话只保存在本次运行中，不保存密码。
    property var currentUser: null
    property double expiresAt: 0

    // 显示全局登录提示
    footer: BottomNotice { id: sessionNotice }
    // 退出登录并清除本地会话
    function logout() {
        if (currentUser !== null)
            ApiClient.request("POST", "/api/v1/auth/logout", {}, null, true)
        clearSession()
    }
    // 清除本地令牌和登录状态
    function clearSession() {
        ApiClient.clearAccessToken()
        // 置空后，下方 Loader 会自动切回登录页。
        currentUser = null
        expiresAt = 0
    }
    // 每秒检查登录是否过期
    Timer {
        interval: 1000
        repeat: true
        running: window.currentUser !== null
        onTriggered: {
            if (Date.now() >= window.expiresAt) window.logout()
        }
    }
    // 监听所有请求的响应，登录失效时退出
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (result.status === 401 && window.currentUser !== null) window.logout()
        }
    }
    // 根据登录状态和用户角色切换页面
    Loader {
        anchors.fill: parent
        sourceComponent: !window.currentUser ? loginPage
            : window.currentUser.role === "admin" ? adminPage : readerPage
    }
    // 登录页：接收登录成功信号，保存用户和过期时间
    Component {
        id: loginPage
        LoginPage {
            onLoginSucceeded: function(user, expiresIn) {
                sessionNotice.show("")
                // 将有效秒数换算为过期时间戳
                window.expiresAt = Date.now() + expiresIn * 1000
                window.currentUser = user
            }
        }
    }
    // 读者端：传入用户资料，处理昵称更新、退出和密码变更
    Component {
        id: readerPage
        ReaderHome {
            currentUser: window.currentUser || ({})
            displayName: window.currentUser ? window.currentUser.display_name : ""
            // 更新昵称并刷新用户信息绑定
            onNicknameSaved: function(name) {
                window.currentUser = Object.assign({}, window.currentUser, { display_name: name })
            }
            // 处理读者主动退出
            onLogoutRequested: window.logout()
            // 修改密码后提示重新登录
            onPasswordChanged: {
                window.clearSession()
                sessionNotice.show("密码修改成功，请使用新密码重新登录", true)
            }
        }
    }
    // 管理端：接收退出登录请求
    Component {
        id: adminPage
        AdminHome { onLogoutRequested: window.logout() }
    }
}
