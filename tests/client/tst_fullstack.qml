import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtTest
import LibraCore.Network 1.0
import "../../client/qml/reader" as Reader
import "../../client/qml/admin" as Admin
import "../../client/qml/components" as Parts
import "../../client/qml/auth" as Auth

TestCase {
    id: test
    visible: true
    name: "RealBackendQt"
    function initTestCase() { test.Window.window.width=1280; test.Window.window.height=960 }
    when: windowShown
    width: 1200
    height: 900
    property string pending: ""
    property var response: null
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (id === test.pending) {
                test.response = result;
                test.pending = "";
            }
        }
    }
    function request(method, path, body = null, auth = true) {
        response = null;
        pending = ApiClient.request(method, path, {}, body, auth);
        tryCompare(test, "pending", "", 20000);
        verify(response !== null);
        return response;
    }
    function login(name, password) {
        let r = request("POST", "/api/v1/auth/login", {
            username: name,
            password: password
        }, false);
        compare(r.status, 200, r.message);
        verify(ApiClient.setAccessToken(r.body.data.access_token));
        return r.body.data.user;
    }
    Component {
        id: home
        Reader.ReaderHome {}
    }
    Component {
        id: admin
        Admin.AdminHome {}
    }
    Component {
        id: loanPage
        Reader.MyLoansPage {}
    }
    Component {
        id: favoriteStore
        Parts.FavoriteStore {}
    }
    Component {
        id: borrow
        Parts.BorrowConfirmDialog {}
    }
    Component { id:profilePage; Reader.ProfilePage {} }
    Component { id:passwordPage; Reader.ChangePasswordPage {} }
    Component { id:loginPage; Auth.LoginPage {} }
    function field(item, placeholder) {
        if(item.placeholderText===placeholder) return item
        for(let child of item.children||[]) { let result=field(child,placeholder);if(result)return result }
        return null
    }
    function action(item,label) {
        if(item.text===label) return item
        for(let child of item.children||[]) { let result=action(child,label);if(result)return result }
        return null
    }
    function test_fullflow() {
        failOnWarning(/.*/);
        let loginUI=createTemporaryObject(loginPage,test,{width:1000,height:700})
        verify(loginUI!==null)
        field(loginUI,"请输入账号").text="test-admin"
        field(loginUI,"请输入密码").text=testAdminPassword
        loginUI.login()
        tryCompare(loginUI,"submitting",false,15000)
        compare(loginUI.errorMessage,"")
        compare(request("GET","/api/v1/me").status,200)
        loginUI.destroy();wait(50)
        let user = login("test-admin", testAdminPassword);
        let b = request("POST", "/api/v1/books", {
            title: "Qt end to end",
            author: "Test"
        }).body.data;
        let c = request("POST", "/api/v1/books/" + b.id + "/copies", {
            barcode: "QT-" + Date.now()
        }).body.data;
        let notice = request("POST", "/api/v1/announcements", {
            title: "Qt notice",
            body: "From the real database"
        }).body.data;
        let a = createTemporaryObject(admin, test, {
            width: 1200,
            height: 800
        });
        verify(a !== null);
        for (let page of ["books", "readers", "loans", "csv", "announcements", "profile", "password", "home"]) {
            a.openPage(page);
            wait(300);
            verify(a.activePage !== null);
        }
        a.destroy();
        wait(50);
        user = login("reader-b", testReaderPassword);
        let r = createTemporaryObject(home, test, {
            width: 1200,
            height: 800,
            currentUser: user
        });
        verify(r !== null);
        for (let page of ["books", "favorites", "loans", "home"]) {
            r.openPage(page);
            wait(300);
        }
        let store = createTemporaryObject(favoriteStore, test);
        tryCompare(store, "busy", false, 10000);
        store.toggle(b);
        tryCompare(store, "busy", false, 10000);
        verify(store.contains(b));
        let dialog = createTemporaryObject(borrow, test, {
            book: b
        });
        dialog.open();
        tryVerify(() => dialog.copies.length > 0, 10000);
        // Click the actual confirmation button; the QML component sends the loan request.
        function button(item, label) {
            if (item.text === label)
                return item;
            for (let child of item.children || []) {
                let result = button(child, label);
                if (result)
                    return result;
            }
            return null;
        }
        let confirm = button(dialog.footer, "确认借阅");
        verify(confirm !== null);
        mouseClick(confirm);
        tryCompare(dialog, "visible", false, 10000);
        let records = request("GET", "/api/v1/me/loans").body.data;
        let loan = records.find(item => item.copy_id === c.id);
        verify(loan !== undefined);
        compare(loan.title, b.title);
        compare(request("POST", "/api/v1/loans/" + loan.id + "/return").status, 200);
        store.toggle(b);
        tryCompare(store, "busy", false, 10000);
        verify(!store.contains(b));
        compare(request("PATCH", "/api/v1/me", {
            display_name: "Qt Reader"
        }).status, 200);
        let profileUI=createTemporaryObject(profilePage,test,{width:800,height:650})
        tryVerify(()=>profileUI.user.id!==undefined,10000)
        field(profileUI,"显示姓名").text="Qt UI profile"
        wait(100)
        verify(action(profileUI,"保存").enabled)
        mouseClick(action(profileUI,"保存"))
        tryVerify(()=>profileUI.user.display_name==="Qt UI profile",10000)
        profileUI.destroy();wait(50)
        let passwordUI=createTemporaryObject(passwordPage,test,{width:800,height:650})
        let passwordDone=false
        passwordUI.passwordChanged.connect(()=>passwordDone=true)
        field(passwordUI,"当前密码").text=testReaderPassword
        field(passwordUI,"新密码（至少 8 个字符）").text="Qt-integration-password"
        field(passwordUI,"再次输入新密码").text="Qt-integration-password"
        wait(100)
        verify(action(passwordUI,"修改并重新登录").enabled)
        mouseClick(action(passwordUI,"修改并重新登录"))
        tryVerify(()=>passwordDone,15000)
        passwordUI.destroy();wait(50)
        login("reader-b","Qt-integration-password")
        compare(request("POST","/api/v1/me/password",{current_password:"Qt-integration-password",new_password:testReaderPassword}).status,204)
        login("reader-b",testReaderPassword)
        r.destroy();
        wait(50);
        compare(request("POST", "/api/v1/auth/logout").status, 204);
        compare(request("GET", "/api/v1/me").status, 401);
        login("test-admin", testAdminPassword);
        compare(request("DELETE", "/api/v1/announcements/" + notice.id).status, 204);
        compare(request("DELETE", "/api/v1/books/" + b.id).status, 204);
    }
}
