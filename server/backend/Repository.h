#pragma once
#include "Validation.h"
#include <drogon/orm/DbClient.h>

namespace libra::backend {
// One Repository borrows one transaction connection for the duration of a request.
class Repository {
  public:
    explicit Repository(drogon::orm::DbClient &db) : db_(db) {}
    Json::Value book(const std::string &id, bool lock = false);
    Json::Value books(const Input &in);
    std::string addBook(const Json::Value &body);
    void patchBook(const std::string &id, const Json::Value &body);
    void archiveBook(const std::string &id);
    Json::Value copy(const std::string &id, bool lock = false);
    Json::Value copies(const std::string &bookId, const Page &page);
    std::string addCopy(const std::string &bookId, const std::string &barcode);
    void patchCopy(const std::string &id, const std::string &barcode);
    void copyStatus(const std::string &id, const std::string &status);
    Json::Value user(const std::string &id, bool lock = false);
    Json::Value byUsername(const std::string &username);
    Json::Value readers(const Input &in);
    std::string addUser(const Json::Value &body, const std::string &hash,
                        const std::string &role = "reader");
    void patchReader(const std::string &id, const Json::Value &body);
    void disableReader(const std::string &id);
    unsigned activeLoans(const std::string &reader);
    Json::Value loan(const std::string &id, bool lock = false);
    Json::Value loans(const Input &in, const std::string &reader);
    std::string addLoan(const std::string &copy, const std::string &reader, int days);
    void returnLoan(const std::string &id);
    Json::Value sessionUser(const std::string &digest);
    void addSession(const std::string &digest, const std::string &user, int seconds);
    void removeSession(const std::string &digest);
    void changePassword(const std::string &id, const std::string &hash);
    Json::Value favorites(const Input &in, const std::string &user);
    void addFavorite(const std::string &user, const std::string &book);
    void removeFavorite(const std::string &user, const std::string &book);
    Json::Value announcements(const Input &in);
    Json::Value announcement(const std::string &id, bool lock = false);
    std::string addAnnouncement(const Json::Value &body, const std::string &actor);
    void patchAnnouncement(const std::string &id, const Json::Value &body);
    void archiveAnnouncement(const std::string &id);
    Json::Value statistics();

  private:
    drogon::orm::DbClient &db_;
    void patch(const char *table, const std::string &id, const Json::Value &body);
};
Json::Value publicUser(Json::Value user, bool account = false);
} // namespace libra::backend
