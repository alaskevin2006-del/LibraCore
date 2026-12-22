#include "services/ApiService.h"

#include "Security.h"
#include "services/RecommendationService.h"

#include <set>

namespace libra::backend {

Principal ApiService::authenticate(const Input &in) {
    require(in.token.size() == 64 &&
                in.token.find_first_not_of("0123456789abcdef") == std::string::npos,
            401, "UNAUTHENTICATED", "Bearer token required");

    auto u = repo_.sessionUser(Security::tokenDigest(in.token));
    return {u["id"].asString(), u["role"].asString()};
}

Output ApiService::execute(const Input &in) {
    if (!in.id.empty()) {
        Validator::identifier(in.id);
    }

    for (auto key : {"q", "keyword", "category"}) {
        require(Validator::textLength(Validator::query(in, key)) <= 100, 422,
                "VALIDATION_FAILED", "Search text exceeds 100 characters");
    }

    if (in.query.count("q") && in.query.count("keyword")) {
        require(Validator::query(in, "q") == Validator::query(in, "keyword"), 400,
                "BAD_REQUEST", "q and keyword must agree");
    }

    // 公开操作不需要登录；其余操作先完成认证。
    static const std::set<std::string> publicOps = {
        "login",   "listBooks",         "getBook",        "listCopies",
        "getCopy", "listAnnouncements", "getAnnouncement"};
    Principal actor;

    if (!publicOps.count(in.operation)) {
        actor = authenticate(in);
    }

    static const std::set<std::string> authOps = {
        "login",     "me",           "logout",       "listReaders", "createReader",
        "getReader", "updateReader", "deleteReader", "updateMe",    "changePassword",
        "updateNickname", "resetReaderPassword"};
    static const std::set<std::string> loanOps = {"listLoans", "myLoans", "createLoan", "getLoan",
                                                  "returnLoan"};
    static const std::set<std::string> readerOps = {
        "listFavorites",   "addFavorite",        "removeFavorite",     "listAnnouncements",
        "getAnnouncement", "createAnnouncement", "updateAnnouncement", "deleteAnnouncement"};

    if (in.operation == "recommendBooks" || in.operation == "aiChat") {
        return RecommendationService::prepare(repo_, in);
    }

    if (authOps.count(in.operation)) {
        return auth_.execute(in, actor);
    }
    if (loanOps.count(in.operation)) {
        return loans_.execute(in, actor);
    }
    if (readerOps.count(in.operation)) {
        return readers_.execute(in, actor);
    }

    return catalog_.execute(in, actor);
}

} // namespace libra::backend
