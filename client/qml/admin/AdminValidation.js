.pragma library

// 长编号保留为文字，以免转成 JS 数字后丢掉末位。
function normalizeId(value) {
    if (typeof value === "string" && /^[1-9][0-9]*$/.test(value))
        return value
    if (typeof value === "number" && Number.isSafeInteger(value) && value > 0)
        return String(value)
    return ""
}

function validPageMeta(meta, expectedPage) {
    if (!meta || meta.page !== expectedPage || !Number.isSafeInteger(meta.total) || meta.total < 0
            || !Number.isInteger(meta.page_size) || meta.page_size < 1 || meta.page_size > 100
            || !Number.isInteger(meta.total_pages))
        return false

    if (meta.total === 0)
        return meta.total_pages === 0 || meta.total_pages === 1
    return meta.total_pages === Math.ceil(meta.total / meta.page_size)
}

function validPage(rows, meta, expectedPage) {
    if (!validPageMeta(meta, expectedPage) || !rows || typeof rows === "string"
            || !Number.isSafeInteger(rows.length))
        return false

    const remaining = Math.max(0, meta.total - (expectedPage - 1) * meta.page_size)
    return rows.length === Math.min(meta.page_size, remaining)
}

function publicationDateError(date) {
    if (date === "")
        return ""
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || date.startsWith("0000"))
        return "出版日期格式应为 YYYY-MM-DD"

    const parsed = new Date(date + "T00:00:00Z")
    if (isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== date)
        return "请输入真实有效的出版日期"
    return ""
}
