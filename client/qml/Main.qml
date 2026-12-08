import QtQuick
import QtQuick.Controls.Basic
import LibraCore.Network 1.0
import "reader"
import "admin"
import "auth"
import "components"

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
    property double expiresAt: 0

    function clearSession() { ApiClient.clearAccessToken(); currentUser=null; expiresAt=0 }
    function logout() { logoutRequest.send("POST", "/api/v1/auth/logout") }
    ApiRequest { id:logoutRequest; onSucceeded:window.clearSession(); onFailed:function(result) { if(result.status===401) window.clearSession() } }
    Connections { target:ApiClient; function onSessionExpired() { window.clearSession() } }
    Timer {
        interval: 1000
        repeat: true
        running: window.currentUser !== null
        onTriggered: {
            if (Date.now() >= window.expiresAt) window.clearSession()
        }
    }
    Label { anchors.top:parent.top; anchors.horizontalCenter:parent.horizontalCenter; z:10; text:logoutRequest.error; visible:text!==""&&window.currentUser!==null; color:"#b42318"; textFormat:Text.PlainText }
    Loader {
        anchors.fill: parent
        sourceComponent: !window.currentUser ? loginPage : window.currentUser.role === "admin" ? adminPage : readerPage
    }
    Component {
        id: loginPage
        LoginPage {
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
            displayName: window.currentUser ? window.currentUser.display_name : "开发预览"
            onLogoutRequested: window.clearSession()
        }
    }
    Component {
        id: adminPage
        AdminHome { onLogoutRequested: window.logout() }
    }
}
