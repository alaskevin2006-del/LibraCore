#include "Service.h"
namespace libra::backend {
Output Service::identity(const Input &in, const Principal &actor) {
    const auto &op = in.operation;
    const auto &b = in.body;
    if (op == "login") {
        fields(b, {"username", "password"});
        textField(b, "username", 1, 64, true);
        textField(b, "password", 1, 256, true);
        auto user = repo_.byUsername(b["username"].asString());
        // Equal-cost derivation for unknown usernames; no username enumeration in errors.
        static const std::string dummy = hashPassword(randomHex(24));
        bool valid = verifyPassword(b["password"].asString(),
                                    user.isNull() ? dummy : user["password_hash"].asString());
        require(valid && !user.isNull() && user["is_active"].asBool(), 401, "UNAUTHENTICATED",
                "Invalid or expired credentials");
        auto token = randomHex(32);
        repo_.addSession(tokenDigest(token), user["id"].asString(), policy_.sessionSeconds);
        Json::Value result;
        result["access_token"] = token;
        result["token_type"] = "Bearer";
        result["expires_in"] = policy_.sessionSeconds;
        result["user"] = publicUser(user, true);
        return {data(result)};
    }
    if (op == "me")
        return {data(publicUser(repo_.user(actor.id), true))};
    if (op == "logout") {
        repo_.removeSession(tokenDigest(in.token));
        return {{}, 204};
    }
    if (op == "updateMe") {
        fields(b, {"display_name", "email"});
        readerFields(b, false);
        repo_.user(actor.id, true);
        repo_.patchReader(actor.id, b);
        return {data(publicUser(repo_.user(actor.id), true))};
    }
    if (op == "changePassword") {
        fields(b, {"current_password", "new_password"});
        textField(b, "current_password", 1, 256, true);
        textField(b, "new_password", 8, 256, true);
        auto user = repo_.user(actor.id, true);
        require(verifyPassword(b["current_password"].asString(), user["password_hash"].asString()),
                403, "PASSWORD_MISMATCH", "Current password is incorrect");
        require(b["current_password"] != b["new_password"], 422, "VALIDATION_FAILED",
                "New password must differ from current password");
        repo_.changePassword(actor.id, hashPassword(b["new_password"].asString()));
        return {{}, 204}; // All sessions, including this one, are revoked atomically.
    }
    admin(actor);
    if (op == "listReaders")
        return {repo_.readers(in)};
    if (op == "createReader") {
        readerFields(b, true);
        auto id = repo_.addUser(b, hashPassword(b["password"].asString()));
        return {data(publicUser(repo_.user(id))), 201};
    }
    auto user = repo_.user(in.id, op != "getReader");
    require(user["role"] == "reader", 404, "RESOURCE_NOT_FOUND", "Reader not found");
    if (op == "getReader")
        return {data(publicUser(user))};
    if (op == "updateReader") {
        readerFields(b, false);
        if (b.isMember("is_active") && !b["is_active"].asBool())
            require(repo_.activeLoans(in.id) == 0, 409, "RESOURCE_IN_USE",
                    "Reader has active loans");
        repo_.patchReader(in.id, b);
        return {data(publicUser(repo_.user(in.id)))};
    }
    require(repo_.activeLoans(in.id) == 0, 409, "RESOURCE_IN_USE", "Reader has active loans");
    repo_.disableReader(in.id);
    return {{}, 204};
}
} // namespace libra::backend
