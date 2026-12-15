#pragma once
#include <drogon/drogon.h>
#include <map>
#include <stdexcept>

namespace libra::backend {
struct Problem : std::runtime_error {
    int status;
    std::string code, pointer;
    Problem(int s, std::string c, std::string detail, std::string p = {})
        : std::runtime_error(std::move(detail)), status(s), code(std::move(c)),
          pointer(std::move(p)) {}
};
inline void require(bool ok, int status, const char *code, const char *detail) {
    if (!ok)
        throw Problem(status, code, detail);
}
struct Input {
    std::string operation, id, token;
    Json::Value body;
    std::map<std::string, std::string> query;
};
struct Output {
    Json::Value body;
    int status = 200;
};
struct Principal {
    std::string id, role;
};
struct Policy {
    int loanDays = 30, loanLimit = 5, sessionSeconds = 3600;
};
inline Json::Value data(Json::Value value) {
    Json::Value result;
    result["data"] = std::move(value);
    return result;
}
} // namespace libra::backend
