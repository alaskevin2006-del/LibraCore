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

    function logout() {
<<<<<<< HEAD
        if (currentUser !== null)
            ApiClient.request("POST", "/api/v1/auth/logout", {}, null, true)
=======
>>>>>>> 5e13e41a26896dca72b7a27bc2a417cf0eb815a3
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
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (result.status === 401 && window.currentUser !== null) window.logout()
        }
    }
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
