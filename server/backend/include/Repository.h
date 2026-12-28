#pragma once

#include "Validator.h"

#include <drogon/orm/DbClient.h>

namespace libra::backend {

// 数据访问层：集中全部 SQL，参数化绑定，不拼接用户输入。
// 一个 Repository 在一次请求期间借用一条事务连接。
class Repository {
  public:
    explicit Repository(drogon::orm::DbClient &db) : db_(db) {}

    // 书目与馆藏副本
    Json::Value book(const std::string &id, bool lock = false);
    Json::Value books(const Input &in);
    Json::Value exportBooks(unsigned limit = 0);
    std::string addBook(const Json::Value &body);
    void patchBook(const std::string &id, const Json::Value &body);
    void archiveBook(const std::string &id);
    Json::Value copy(const std::string &id, bool lock = false);
    Json::Value copies(const std::string &bookId, const Page &page);
    std::string addCopy(const std::string &bookId, const std::string &barcode);
    void patchCopy(const std::string &id, const std::string &barcode);
    void copyStatus(const std::string &id, const std::string &status);

    // 读者与账号
    Json::Value user(const std::string &id, bool lock = false);
    Json::Value byUsername(const std::string &username);
    Json::Value readers(const Input &in);
    std::string addUser(const Json::Value &body, const std::string &hash,
                        const std::string &role = "reader");
    void patchReader(const std::string &id, const Json::Value &body);
    void disableReader(const std::string &id);

    // 借阅记录
    unsigned activeLoans(const std::string &reader);
    Json::Value loan(const std::string &id, bool lock = false);
    Json::Value loans(const Input &in, const std::string &reader);
    std::string addLoan(const std::string &copy, const std::string &reader, int days);
    void returnLoan(const std::string &id);

    // 会话
    Json::Value sessionUser(const std::string &digest);
    void addSession(const std::string &digest, const std::string &user, int seconds);
    void removeSession(const std::string &digest);
    void changePassword(const std::string &id, const std::string &hash);

    // 收藏与公告
    Json::Value favorites(const Input &in, const std::string &user);
    void addFavorite(const std::string &user, const std::string &book);
    void removeFavorite(const std::string &user, const std::string &book);
    Json::Value announcements(const Input &in);
    Json::Value announcement(const std::string &id, bool lock = false);
    std::string addAnnouncement(const Json::Value &body, const std::string &actor);
    void patchAnnouncement(const std::string &id, const Json::Value &body);
    void archiveAnnouncement(const std::string &id);

    // 统计
    Json::Value statistics();

    // 用户记录的对外脱敏视图；account=true 时附带角色（仅本人或管理员场景）。
    static Json::Value publicUser(Json::Value user, bool account = false);

  private:
    drogon::orm::DbClient &db_;

    // 按白名单字段逐列 UPDATE；表名与字段名只来自校验后的允许清单。
    void patch(const char *table, const std::string &id, const Json::Value &body);
};

} // namespace libra::backend
