import QtQuick
import LibraCore.Network 1.0
import "AdminValidation.js" as Validation

// 所有页读完并核对条数后，才把整份列表交给页面。
Item {
    id: query
    visible: false
    property string path: ""
    property var filters: ({})
    property string requestId: ""
    property bool loading: false
    property int nextPage: 1
    property int expectedTotal: -1
    property int expectedSize: 0
    property var collected: []
    property var seen: new Set()
    signal completed(var rows)
    signal failed(string message)
    function errorText(result) {
        if (result.status === 401) return "登录已失效，请重新登录"
        if (result.status === 403) return "当前账号没有操作权限"
        if (result.status === 404 || result.status === 405) return "服务暂不可用（HTTP " + result.status + "）"
        return (result.body && result.body.detail) || result.message || "请求失败"
    }
    function start(endpoint, conditions) {
        if (loading) return
        path = endpoint
        filters = conditions || ({})
        nextPage = 1
        expectedTotal = -1
        expectedSize = 0
        collected = []
        seen = new Set()
        loading = true
        requestPage()
    }
    function requestPage() {
        requestId = ApiClient.request("GET", path, Object.assign({}, filters, {page: nextPage, page_size: 100}), null, true)
    }
    function fail(message) {
        loading = false
        requestId = ""
        collected = []
        failed(message)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (!query.loading || query.requestId === "" || id !== query.requestId) return
            query.requestId = ""
            if (!result.ok || result.status !== 200) { query.fail(query.errorText(result)); return }
            let body = result.body
            let m = body ? body.meta : null
            let rows = body ? body.data : null
            if (!Validation.validPage(rows, m, query.nextPage)) {
                query.fail("列表数据不完整，请刷新重试"); return
            }
            if (query.nextPage === 1) { query.expectedTotal = m.total; query.expectedSize = m.page_size }
            if (m.total > 10000 || m.total !== query.expectedTotal || m.page_size !== query.expectedSize) {
                query.fail("数据超过 10000 条或查询期间发生变化，请缩小查询范围或刷新"); return
            }
            for (let row of rows) {
                let key = row ? Validation.normalizeId(row.id) : ""
                if (key === "" || query.seen.has(key)) { query.fail("记录编号缺失或重复，请刷新重试"); return }
                query.seen.add(key)
                query.collected.push(row)
            }
            if (query.nextPage < m.total_pages) { query.nextPage++; query.requestPage(); return }
            if (query.collected.length !== query.expectedTotal) { query.fail("未读取全部记录"); return }
            let all = query.collected.slice()
            query.loading = false
            query.completed(all)
        }
    }
}
