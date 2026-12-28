#pragma once

#include <drogon/drogon.h>

#include <map>
#include <stdexcept>

// 本后端的公共数据类型与断言辅助。类型只承载数据，不含业务逻辑。
namespace libra::backend {

// 业务异常：status/code/pointer 由 HTTP 层转成 problem+json 响应。
struct Problem : std::runtime_error {
    int status;
    std::string code, pointer;

    Problem(int s, std::string c, std::string detail, std::string p = {})
        : std::runtime_error(std::move(detail)), status(s), code(std::move(c)),
          pointer(std::move(p)) {}
};

// 一次请求的全部输入：操作名、路径 ID、Bearer token、JSON 请求体、查询参数。
struct Input {
    std::string operation, id, token;
    Json::Value body;
    std::map<std::string, std::string> query;
};

// 一次请求的输出：响应体与 HTTP 状态码。
struct Output {
    Json::Value body;
    int status = 200;
};

// 已通过认证的调用者。
struct Principal {
    std::string id, role;
};

// 业务策略：借期、借阅上限、会话时长，由启动配置注入。
struct Policy {
    int loanDays = 30, loanLimit = 5, sessionSeconds = 3600;
};

// 分页参数：页码从 1 开始，size 为每页条数。
struct Page {
    unsigned number = 1, size = 20;

    uint64_t offset() const {
        return uint64_t(number - 1) * size;
    }
};

// 条件不满足时抛出对应Problem；所有业务校验的统一出口。
inline void require(bool ok, int status, const char *code, const char *detail) {
    if (!ok) {
        throw Problem(status, code, detail);
    }
}

// 包装成 {data: ...} 响应壳。
inline Json::Value data(Json::Value value) {
    Json::Value result;
    result["data"] = std::move(value);
    return result;
}

// 要求管理员角色。
inline void requireAdmin(const Principal &p) {
    require(p.role == "admin", 403, "PERMISSION_DENIED", "Administrator role required");
}

// 要求管理员或借阅记录所属的读者本人。
inline void requireOwnerOrAdmin(const Principal &p, const Json::Value &loan) {
    require(p.role == "admin" || p.id == loan["reader_id"].asString(), 403,
            "PERMISSION_DENIED", "Loan belongs to another reader");
}

} // namespace libra::backend
