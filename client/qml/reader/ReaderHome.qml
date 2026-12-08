pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Page {
    id: root
    property var currentUser: ({})
    property string displayName: currentUser.display_name || "读者"
    property string currentPage: "home"
    signal logoutRequested
    FavoriteStore {
        id: favorites
    }
    function openPage(name) {
        currentPage = name;
        stack.clear();
        stack.push(name === "books" ? books : name === "favorites" ? saved : name === "loans" ? loans : home);
    }
    function openBook(book) {
        stack.push(detail, {
            book: book
        });
    }
    ColumnLayout {
        anchors.fill: parent
        ReaderNavigation {
            Layout.fillWidth: true
            currentPage: root.currentPage
            displayName: root.displayName
            onPageRequested: function (name) {
                root.openPage(name);
            }
            onAccountRequested: function (action) {
                if (action === "logout")
                    root.logoutRequested();
                else
                    stack.push(action === "password" ? password : profile);
            }
        }
        Label {
            visible: favorites.error !== ""
            text: favorites.error
            color: "#b42318"
            textFormat: Text.PlainText
        }
        StackView {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 20
            initialItem: home
        }
    }
    Component {
        id: home
        ReaderIndexPage {
            onBrowseBooksRequested: root.openPage("books")
            onBookRequested: function (book) {
                root.openBook(book);
            }
            onAnnouncementRequested: function (item) {
                stack.push(announcement, {
                    announcementId: item.id,
                    title: item.title,
                    publishTime: item.time,
                    bodyText: item.body
                });
            }
        }
    }
    Component {
        id: books
        ReaderBooksPage {
            onBookRequested: function (book) {
                root.openBook(book);
            }
        }
    }
    Component {
        id: saved
        MyFavoritesPage {
            favoriteStore: favorites
            onBookRequested: function (book) {
                root.openBook(book);
            }
        }
    }
    Component {
        id: loans
        MyLoansPage {
            onBookRequested: function (book) {
                root.openBook(book);
            }
        }
    }
    Component {
        id: detail
        BookDetailPage {
            favoriteStore: favorites
            onBackRequested: stack.pop()
        }
    }
    Component {
        id: announcement
        AnnouncementPage {
            onBackRequested: stack.pop()
        }
    }
    Component {
        id: profile
        ProfilePage {
            onBackRequested: stack.pop()
            onUserChanged: root.currentUser = user
        }
    }
    Component {
        id: password
        ChangePasswordPage {
            onBackRequested: stack.pop()
            onPasswordChanged: root.logoutRequested()
        }
    }
}
