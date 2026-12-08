import QtQuick

Item {
    id: root
    visible: false
    property var books: []
    property var pending: []
    property int nextPage: 1
    readonly property bool busy: read.busy || write.busy
    readonly property string error: read.error || write.error
    function contains(book) {
        return book && books.some(item => item.id === book.id);
    }
    function reload() {
        if (busy)
            return;
        pending = [];
        nextPage = 1;
        read.send("GET", "/api/v1/me/favorites", {
            page: nextPage,
            page_size: 100
        });
    }
    function toggle(book) {
        if (busy || !book || !book.id)
            return;
        if (contains(book))
            write.send("DELETE", "/api/v1/me/favorites/" + book.id);
        else
            write.send("POST", "/api/v1/me/favorites", {}, {
                book_id: book.id
            });
    }
    ApiRequest {
        id: read
        onSucceeded: function (data, meta) {
            root.pending = root.pending.concat(data);
            if (root.nextPage < meta.total_pages) {
                root.nextPage++;
                read.send("GET", "/api/v1/me/favorites", {
                    page: root.nextPage,
                    page_size: 100
                });
            } else
                root.books = root.pending;
        }
    }
    ApiRequest {
        id: write
        onSucceeded: root.reload()
    }
    Component.onCompleted: reload()
}
