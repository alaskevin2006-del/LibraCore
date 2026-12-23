import QtQuick
import LibraCore.Network 1.0

// 所有页读完并核对条数后，才把整份列表交给页面。
Item {
    id: query
    visible: false
    property string path: ""
    property string request_id: ""
    property bool loading: false
    property int next_page: 1
    property int need_total: -1
    property var all_rows: []
    property var seen: new Set()
    signal completed(var rows)
    signal failed(string message)
    function error_text(result) {
        if (result.errorKind === "network") return result.message
        if (result.status === 401) return "登录已失效，请重新登录"
        if (result.status === 403) return "当前账号没有操作权限"
        if (result.status === 404 || result.status === 405) return "服务暂不可用（HTTP " + result.status + "）"
        return (result.body && result.body.detail) || result.message || "请求失败"
    }
    function ask_page() {
        request_id = ApiClient.request("GET", path, { page: next_page, page_size: 100 }, null, true)
    }
    function start(url) {
        if (loading) return
        path = url
        next_page = 1
        need_total = -1
        all_rows = []
        seen = new Set()
        loading = true
        ask_page()
    }
    function fail(message) {
        loading = false
        request_id = ""
        all_rows = []
        failed(message)
    }
    Connections {
        target: ApiClient
        function onRequestFinished(id, result) {
            if (!query.loading || query.request_id === "" || id !== query.request_id) return
            query.request_id = ""
            if (!result.ok || result.status !== 200) {
                query.fail(query.error_text(result))
                return
            }

            const meta = result.body && result.body.meta
            const rows = result.body && result.body.data
            if (!rows || typeof rows.length !== "number" || !meta || meta.page !== query.next_page) {
                query.fail("列表数据不完整，请刷新重试")
                return
            }
            if (query.next_page === 1)
                query.need_total = meta.total
            if (meta.total > 10000 || meta.total !== query.need_total) {
                query.fail("数据超过 10000 条或查询期间发生变化，请缩小查询范围或刷新")
                return
            }

            for (let index = 0; index < rows.length; index++) {
                const row = rows[index]
                const row_id = row ? String(row.id ?? "") : ""
                if (row_id === "" || query.seen.has(row_id)) {
                    query.fail("记录编号缺失或重复，请刷新重试")
                    return
                }
                query.seen.add(row_id)
                query.all_rows.push(row)
            }
            if (query.next_page < meta.total_pages) {
                query.next_page++
                query.ask_page()
                return
            }
            if (query.all_rows.length !== query.need_total) {
                query.fail("未读取全部记录")
                return
            }
            const all = query.all_rows.slice()
            query.loading = false
            query.completed(all)
        }
    }
}
