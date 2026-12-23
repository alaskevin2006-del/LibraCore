#include "services/AuthService.h"

#include "Security.h"

namespace libra::backend {

Output AuthService::updateProfile(const Principal &actor, Json::Value changes) {
    // 自助修改只认登录身份，不能借用管理员接口的 is_active 字段。
    Validator::fields(changes, {"display_name", "email"});
    if (changes.isMember("display_name") && changes["display_name"].isString()) {
        changes["display_name"] = Validator::trim(changes["display_name"].asString());
    }
    repo_.user(actor.id, true);
    repo_.patchReader(actor.id, changes);
    return {data(Repository::publicUser(repo_.user(actor.id), true))};
}

Output AuthService::resetReaderPassword(const Input &in) {
    Validator::fields(in.body, {"new_password"});
    Validator::textField(in.body, "new_password", 8, 256, true);

    const auto user = repo_.user(in.id, true);
    require(user["role"] == "reader", 404, "RESOURCE_NOT_FOUND", "Reader not found");

    // 与本人改密复用相同的哈希和会话撤销事务，不改变账号的启停状态。
    repo_.changePassword(in.id, Security::hashPassword(in.body["new_password"].asString()));
    return {{}, 204};
}

Output AuthService::execute(const Input &in, const Principal &actor) {
    const auto &op = in.operation;
    const auto &b = in.body;

    if (op == "login") {
        Validator::fields(b, {"username", "password"});
        Validator::textField(b, "username", 1, 64, true);
        Validator::textField(b, "password", 1, 256, true);

        auto user = repo_.byUsername(b["username"].asString());
        // 用户名不存在时也做同等成本的派生，错误信息不暴露账号是否存在。
        static const std::string dummy = Security::hashPassword(Security::randomHex(24));
        bool valid = Security::verifyPassword(b["password"].asString(),
                                              user.isNull() ? dummy
                                                            : user["password_hash"].asString());

        require(valid && !user.isNull(), 401, "UNAUTHENTICATED",
                "Invalid or expired credentials");
        // 密码正确但账号已停用：明确告知，避免读者误以为密码错误。
        require(user["is_active"].asBool(), 403, "ACCOUNT_DISABLED", "Account is disabled");

        auto token = Security::randomHex(32);
        repo_.addSession(Security::tokenDigest(token), user["id"].asString(),
                         policy_.sessionSeconds);

        Json::Value result;
        result["access_token"] = token;
        result["token_type"] = "Bearer";
        result["expires_in"] = policy_.sessionSeconds;
        result["user"] = Repository::publicUser(user, true);
        return {data(result)};
    }

    if (op == "me") {
        return {data(Repository::publicUser(repo_.user(actor.id), true))};
    }

    if (op == "logout") {
        repo_.removeSession(Security::tokenDigest(in.token));
        return {{}, 204};
    }

    if (op == "updateMe") {
        return updateProfile(actor, b);
    }

    if (op == "updateNickname") {
        Validator::fields(b, {"nickname"});
        Validator::textField(b, "nickname", 1, 100, true);
        Json::Value changes;
        changes["display_name"] = b["nickname"];
        return updateProfile(actor, changes);
    }

    if (op == "changePassword") {
        Validator::fields(b, {"current_password", "new_password"});
        Validator::textField(b, "current_password", 1, 256, true);
        Validator::textField(b, "new_password", 8, 256, true);

        auto user = repo_.user(actor.id, true);

        require(Security::verifyPassword(b["current_password"].asString(),
                                         user["password_hash"].asString()),
                403, "PASSWORD_MISMATCH", "Current password is incorrect");
        require(b["current_password"] != b["new_password"], 422, "VALIDATION_FAILED",
                "New password must differ from current password");

        // 改密生效的同时原子撤销包括本次在内的全部会话。
        repo_.changePassword(actor.id, Security::hashPassword(b["new_password"].asString()));
        return {{}, 204};
    }

    requireAdmin(actor);

    if (op == "resetReaderPassword") {
        return resetReaderPassword(in);
    }

    if (op == "listReaders") {
        return {repo_.readers(in)};
    }

    if (op == "createReader") {
        Validator::readerFields(b, true);
        auto id = repo_.addUser(b, Security::hashPassword(b["password"].asString()));
        return {data(Repository::publicUser(repo_.user(id))), 201};
    }

    auto user = repo_.user(in.id, op != "getReader");

    require(user["role"] == "reader", 404, "RESOURCE_NOT_FOUND", "Reader not found");

    if (op == "getReader") {
        return {data(Repository::publicUser(user))};
    }

    if (op == "updateReader") {
        Validator::readerFields(b, false);

        if (b.isMember("is_active") && !b["is_active"].asBool()) {
            require(repo_.activeLoans(in.id) == 0, 409, "RESOURCE_IN_USE",
                    "Reader has active loans");
        }

        repo_.patchReader(in.id, b);
        return {data(Repository::publicUser(repo_.user(in.id)))};
    }

    require(op == "deleteReader", 404, "RESOURCE_NOT_FOUND", "Unknown reader operation");
    require(repo_.activeLoans(in.id) == 0, 409, "RESOURCE_IN_USE", "Reader has active loans");
    repo_.disableReader(in.id);
    return {{}, 204};
}

} // namespace libra::backend
