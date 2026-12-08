#include "Service.h"
#include <set>
namespace libra::backend {
Principal Service::authenticate(const Input &in) {
    require(in.token.size() == 64 &&
                in.token.find_first_not_of("0123456789abcdef") == std::string::npos,
            401, "UNAUTHENTICATED", "Bearer token required");
    auto u = repo_.sessionUser(tokenDigest(in.token));
    return {u["id"].asString(), u["role"].asString()};
}
Output Service::execute(const Input &in) {
    if (!in.id.empty())
        identifier(in.id);
    for (auto key : {"q", "keyword", "category"})
        require(textLength(query(in, key)) <= 100, 422, "VALIDATION_FAILED",
                "Search text exceeds 100 characters");
    if (in.query.count("q") && in.query.count("keyword"))
        require(query(in, "q") == query(in, "keyword"), 400, "BAD_REQUEST",
                "q and keyword must agree");
    static const std::set<std::string> publicOps = {
        "login",   "listBooks",         "getBook",        "listCopies",
        "getCopy", "listAnnouncements", "getAnnouncement"};
    Principal actor;
    if (!publicOps.count(in.operation))
        actor = authenticate(in);
    static const std::set<std::string> identityOps = {
        "login",     "me",           "logout",       "listReaders", "createReader",
        "getReader", "updateReader", "deleteReader", "updateMe",    "changePassword"};
    static const std::set<std::string> readerOps = {
        "listFavorites",   "addFavorite",        "removeFavorite",     "listAnnouncements",
        "getAnnouncement", "createAnnouncement", "updateAnnouncement", "deleteAnnouncement"};
    static const std::set<std::string> loanOps = {"listLoans", "myLoans", "createLoan", "getLoan",
                                                  "returnLoan"};
    if (identityOps.count(in.operation))
        return identity(in, actor);
    if (loanOps.count(in.operation))
        return circulation(in, actor);
    if (readerOps.count(in.operation))
        return readerServices(in, actor);
    return catalog(in, actor);
}
} // namespace libra::backend
