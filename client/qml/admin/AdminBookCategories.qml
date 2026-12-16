pragma ComponentBehavior: Bound
import QtQuick
import LibraCore.Network 1.0
import "AdminValidation.js" as Validation

Item {
    id: catalog
    visible: false

    property var categories: []
    property bool loading: false
    property string error: ""
    property int nextPage: 1
    property double expectedTotal: -1
    property int expectedPageSize: 0
    property var names: new Set()

    function reload() {
        nextRequest.stop()
        nextPage = 1
        expectedTotal = -1
        expectedPageSize = 0
        names = new Set()
        error = ""
        loading = true
        categoryApi.search("", 1, 100)
    }

    function fail(message) {
        loading = false
        error = message
    }

    BookService {
        id: categoryApi
        onBooksReceived: function(books, meta) {
            if (!catalog.loading)
                return
            if (!Validation.validPage(books, meta, catalog.nextPage)) {
                catalog.fail("书目分页不完整")
                return
            }
            if (catalog.nextPage === 1) {
                catalog.expectedTotal = meta.total
                catalog.expectedPageSize = meta.page_size
            } else if (meta.total !== catalog.expectedTotal || meta.page_size !== catalog.expectedPageSize) {
                catalog.fail("读取期间书目列表发生变化")
                return
            }

            for (const book of books) {
                const name = typeof book.category === "string" ? book.category.trim() : ""
                if (name !== "")
                    catalog.names.add(name)
            }
            if (catalog.nextPage < meta.total_pages) {
                catalog.nextPage++
                nextRequest.start()
                return
            }
            catalog.categories = Array.from(catalog.names).sort((a, b) => a.localeCompare(b))
            catalog.loading = false
        }
        onStateChanged: {
            if (catalog.loading && categoryApi.error !== "")
                catalog.fail(categoryApi.error)
        }
    }

    // 等当前结果处理完，再请求下一页，避免影响正在显示的图书列表。
    Timer {
        id: nextRequest
        interval: 1
        onTriggered: categoryApi.search("", catalog.nextPage, 100)
    }
}
