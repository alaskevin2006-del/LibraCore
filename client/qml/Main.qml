import QtQuick
import QtQuick.Controls.Basic
import LibraCore.Network 1.0
import "reader"
import "admin"
import "auth"

ApplicationWindow {
    id: window
    width: 1000
    height: 700
    minimumWidth: 900
    minimumHeight: 500
    visibility: Window.Maximized
    title: "LibraCore 图书馆管理系统"
    // 会话只保存在本次运行中，不保存密码。
    property var currentUser: null
    property string previewRole: ""
    property double expiresAt: 0

<<<<<<< HEAD
    function logout() {
        ApiClient.clearAccessToken()
        previewRole = ""
        currentUser = null
        expiresAt = 0
    }
    Timer {
        interval: 1000
        repeat: true
        running: window.currentUser !== null
        onTriggered: {
            if (Date.now() >= window.expiresAt) window.logout()
        }
    }
=======
    // 登录尚未接入，默认预览读者端。
    // 开发时改成 "admin" 可预览管理端；后续由真实登录角色决定。
    // 这个属性只用于界面选择，权限仍需后端校验。
    property string previewRole: "admin"

>>>>>>> 553bdba861ab85603c4298b69ced19b04fa00239
    Loader {
        anchors.fill: parent
        sourceComponent: window.previewRole !== ""
            ? (window.previewRole === "admin" ? adminPage : readerPage)
            : !window.currentUser ? loginPage
            : window.currentUser.role === "admin" ? adminPage : readerPage
    }
    Component {
        id: loginPage
        LoginPage {
            onPreviewRequested: function(role) {
                ApiClient.clearAccessToken()
                window.previewRole = role
            }
            onLoginSucceeded: function(user, expiresIn) {
                window.expiresAt = Date.now() + expiresIn * 1000
                window.currentUser = user
            }
        }
    }
    Component {
        id: readerPage
        ReaderHome {
            currentUser: window.currentUser || ({ id: "demo-reader", username: "demo_reader", display_name: "演示读者", role: "reader" })
            previewMode: window.previewRole === "reader"
            displayName: window.currentUser ? window.currentUser.display_name : "开发预览"
            onLogoutRequested: window.logout()
        }
    }
    Component {
        id: adminPage
        AdminHome { onLogoutRequested: window.logout() }
    }
}
