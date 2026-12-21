pragma ComponentBehavior: Bound
import QtQuick
import LibraCore.Network 1.0

Item {
    id: catalog
    visible: false

    property var categories: []
    property bool loading: false
    property string error: ""
    property int next_page: 1
    property double need_total: -1
    property var names: new Set()

    function reload() {
        next_ask.stop()
        next_page = 1
        need_total = -1
        names = new Set()
        error = ""
        loading = true
        kind_search.search("", 1, 100)
    }

    function fail(message) {
        loading = false
        error = message
    }

    BookService {
        id: kind_search
        onBooksReceived: function(books, meta) {
            if (!catalog.loading)
                return
            if (meta.page !== catalog.next_page) {
                catalog.fail("书目分页不完整")
                return
            }
            if (catalog.next_page === 1) {
                catalog.need_total = meta.total
            } else if (meta.total !== catalog.need_total) {
                catalog.fail("读取期间书目列表发生变化")
                return
            }

            for (const book of books) {
                const name = typeof book.category === "string" ? book.category.trim() : ""
                if (name !== "")
                    catalog.names.add(name)
            }
            if (catalog.next_page < meta.total_pages) {
                catalog.next_page++
                next_ask.start()
                return
            }
            catalog.categories = Array.from(catalog.names).sort((a, b) => a.localeCompare(b))
            catalog.loading = false
        }
        onStateChanged: {
            if (catalog.loading && kind_search.error !== "")
                catalog.fail(kind_search.error)
        }
    }

    // 等当前结果处理完，再请求下一页，避免影响正在显示的图书列表。
    Timer {
        id: next_ask
        interval: 1
        onTriggered: kind_search.search("", catalog.next_page, 100)
    }
}
