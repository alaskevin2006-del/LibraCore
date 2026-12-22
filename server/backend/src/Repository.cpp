#include "Repository.h"

#include <set>

namespace libra::backend {

namespace {

// 数据行转 JSON：整数列保持数字、is_active 转布尔、*_at 列补 ISO 时间标记。
Json::Value rowJson(const drogon::orm::Row &row) {
    static const std::set<std::string> counts = {"total_copies", "available_copies", "total",
                                                 "active",       "overdue",          "count",
                                                 "book_total",   "reader_total"};
    Json::Value out(Json::objectValue);

    for (size_t i = 0; i < row.size(); ++i) {
        auto f = row[i];
        std::string name = f.name();

        if (f.isNull()) {
            out[name] = Json::Value();
        } else if (name == "is_active") {
            out[name] = f.as<int>() != 0;
        } else if (counts.count(name)) {
            out[name] = Json::Int64(f.as<int64_t>());
        } else {
            auto value = f.as<std::string>();

            if (name.size() > 3 && name.substr(name.size() - 3) == "_at" &&
                value.size() == 19) {
                value[10] = 'T';
                value += 'Z';
            }

            out[name] = value;
        }
    }

    return out;
}

Json::Value rowsJson(const drogon::orm::Result &rows) {
    Json::Value out(Json::arrayValue);

    for (const auto &r : rows) {
        out.append(rowJson(r));
    }

    return out;
}

// 取首行；空结果统一抛 404。
Json::Value first(const drogon::orm::Result &rows) {
    if (rows.empty()) {
        throw Problem(404, "RESOURCE_NOT_FOUND", "Resource not found");
    }

    return rowJson(rows[0]);
}

// 书目查询的基础 SELECT：附馆藏总量与可借数量两个派生列。
const std::string bookSelect =
    "SELECT b.*, (SELECT COUNT(*) FROM book_copies c WHERE c.book_id=b.id AND c.status<>'retired') "
    "total_copies, (SELECT COUNT(*) FROM book_copies c WHERE c.book_id=b.id AND "
    "c.status='available') available_copies FROM books b ";

// 借阅查询的基础 SELECT：关联副本条码、书名与读者姓名。
const std::string loanSelect =
    "SELECT l.id,l.copy_id,l.reader_id,l.status,l.borrowed_at,l.due_at,l.returned_at,"
    "c.book_id,c.barcode,b.title,b.author,u.display_name reader_name "
    "FROM borrow_records l JOIN book_copies c ON c.id=l.copy_id "
    "JOIN books b ON b.id=c.book_id JOIN users u ON u.id=l.reader_id ";

// LIKE 模糊匹配模式：转义 % _ !，防止用户输入被当作通配符。
std::string pattern(const std::string &value) {
    std::string s = "%";

    for (char c : value) {
        if (c == '%' || c == '_' || c == '!') {
            s += '!';
        }
        s += c;
    }

    return s + "%";
}

} // namespace

Json::Value Repository::book(const std::string &id, bool lock) {
    // 锁定读必须返回当前状态，不能用可重复读快照。
    // 锁不与聚合子查询合用：引擎可能先锁子表行，打乱我们设定的锁顺序。
    if (lock) {
        return first(db_.execSqlSync("SELECT * FROM books WHERE id=? FOR UPDATE", id));
    }

    return first(db_.execSqlSync(bookSelect + "WHERE b.id=?", id));
}

Json::Value Repository::books(const Input &in) {
    auto p = Validator::pagination(in);
    auto q = Validator::query(in, "q");

    if (!in.query.count("q")) {
        q = Validator::query(in, "keyword");
    }

    auto cat = Validator::query(in, "category"), pat = pattern(q);
    std::string where =
        "WHERE b.status='active' AND (?='' OR b.title LIKE ? ESCAPE '!' OR b.author LIKE ? ESCAPE "
        "'!' OR b.isbn LIKE ? ESCAPE '!') AND (?='' OR b.category=?) ";
    auto n = db_.execSqlSync("SELECT COUNT(*) total FROM books b " + where, q, pat, pat, pat, cat,
                             cat)[0]["total"]
                 .as<uint64_t>();
    auto rows = db_.execSqlSync(bookSelect + where + "ORDER BY b.id DESC LIMIT ? OFFSET ?", q, pat,
                                pat, pat, cat, cat, p.size, p.offset());
    return Validator::pageResult(rowsJson(rows), n, p);
}

Json::Value Repository::exportBooks(unsigned limit) {
    const auto sql = bookSelect + "WHERE b.status='active' ORDER BY b.id DESC";
    if (limit) {
        return rowsJson(db_.execSqlSync(sql + " LIMIT ?", limit));
    }
    return rowsJson(db_.execSqlSync(sql));
}

std::string Repository::addBook(const Json::Value &b) {
    Validator::bookFields(b, true);
    auto id = std::to_string(db_.execSqlSync("INSERT INTO books(title,author) VALUES(?,?)",
                                             b["title"].asString(), b["author"].asString())
                                 .insertId());
    patch("books", id, b);
    return id;
}

void Repository::patch(const char *table, const std::string &id, const Json::Value &b) {
    // 表名与字段名只来自服务层校验后的允许清单；值一律参数绑定。
    for (const auto &key : b.getMemberNames()) {
        std::string sql = std::string("UPDATE ") + table + " SET " + key + "=? WHERE id=?";

        if (b[key].isNull()) {
            db_.execSqlSync(sql, nullptr, id);
        } else if (b[key].isBool()) {
            db_.execSqlSync(sql, b[key].asBool(), id);
        } else {
            db_.execSqlSync(sql, b[key].asString(), id);
        }
    }
}

void Repository::patchBook(const std::string &id, const Json::Value &b) {
    Validator::bookFields(b, false);
    patch("books", id, b);
}

void Repository::archiveBook(const std::string &id) {
    auto rows = db_.execSqlSync(
        "SELECT id FROM book_copies WHERE book_id=? AND status='borrowed' FOR UPDATE", id);

    require(rows.empty(), 409, "RESOURCE_IN_USE", "Book has active loans");
    db_.execSqlSync(
        "UPDATE book_copies SET status='retired' WHERE book_id=? AND status='available'", id);
    db_.execSqlSync("UPDATE books SET status='archived' WHERE id=?", id);
}

Json::Value Repository::copy(const std::string &id, bool lock) {
    return first(db_.execSqlSync(
        std::string("SELECT * FROM book_copies WHERE id=?") + (lock ? " FOR UPDATE" : ""), id));
}

Json::Value Repository::copies(const std::string &id, const Page &p) {
    auto n =
        db_.execSqlSync("SELECT COUNT(*) total FROM book_copies WHERE book_id=?", id)[0]["total"]
            .as<uint64_t>();

    return Validator::pageResult(
        rowsJson(db_.execSqlSync(
            "SELECT * FROM book_copies WHERE book_id=? ORDER BY id DESC LIMIT ? OFFSET ?", id,
            p.size, p.offset())),
        n, p);
}

std::string Repository::addCopy(const std::string &id, const std::string &barcode) {
    return std::to_string(
        db_.execSqlSync("INSERT INTO book_copies(book_id,barcode) VALUES(?,?)", id, barcode)
            .insertId());
}

void Repository::patchCopy(const std::string &id, const std::string &barcode) {
    db_.execSqlSync("UPDATE book_copies SET barcode=? WHERE id=?", barcode, id);
}

void Repository::copyStatus(const std::string &id, const std::string &status) {
    db_.execSqlSync("UPDATE book_copies SET status=? WHERE id=?", status, id);
}

Json::Value Repository::user(const std::string &id, bool lock) {
    return first(db_.execSqlSync(
        std::string("SELECT * FROM users WHERE id=?") + (lock ? " FOR UPDATE" : ""), id));
}

Json::Value Repository::byUsername(const std::string &name) {
    // 登录与改密/停用串行化：防止旧密码在并发撤销已提交后又建立新会话。
    auto r = db_.execSqlSync("SELECT * FROM users WHERE username=? FOR UPDATE", name);
    return r.empty() ? Json::Value() : rowJson(r[0]);
}

Json::Value Repository::readers(const Input &in) {
    auto p = Validator::pagination(in);
    auto pat = pattern(Validator::query(in, "q"));
    std::string where = "FROM users WHERE role='reader' AND (username LIKE ? ESCAPE '!' OR "
                        "display_name LIKE ? ESCAPE '!') ";
    auto n = db_.execSqlSync("SELECT COUNT(*) total " + where, pat, pat)[0]["total"]
                 .as<uint64_t>();
    auto rows = rowsJson(db_.execSqlSync("SELECT * " + where + "ORDER BY id DESC LIMIT ? OFFSET ?",
                                         pat, pat, p.size, p.offset()));

    for (auto &r : rows) {
        r = publicUser(r);
    }

    return Validator::pageResult(rows, n, p);
}

std::string Repository::addUser(const Json::Value &b, const std::string &hash,
                                const std::string &role) {
    auto id = std::to_string(
        db_.execSqlSync(
               "INSERT INTO users(username,password_hash,role,display_name) VALUES(?,?,?,?)",
               b["username"].asString(), hash, role, b["display_name"].asString())
            .insertId());

    if (b.isMember("email")) {
        Json::Value patch;
        patch["email"] = b["email"];
        patchReader(id, patch);
    }

    return id;
}

void Repository::patchReader(const std::string &id, const Json::Value &b) {
    Validator::readerFields(b, false);
    patch("users", id, b);

    // 停用账号同时撤销其全部会话。
    if (b.isMember("is_active") && !b["is_active"].asBool()) {
        db_.execSqlSync("DELETE FROM sessions WHERE user_id=?", id);
    }
}

void Repository::disableReader(const std::string &id) {
    Json::Value b;
    b["is_active"] = false;
    patchReader(id, b);
}

unsigned Repository::activeLoans(const std::string &reader) {
    return db_
        .execSqlSync(
            "SELECT id FROM borrow_records WHERE reader_id=? AND status='active' FOR UPDATE",
            reader)
        .size();
}

Json::Value Repository::loan(const std::string &id, bool lock) {
    if (!lock) {
        return first(db_.execSqlSync(loanSelect + "WHERE l.id=?", id));
    }

    return first(db_.execSqlSync(
        std::string("SELECT id,copy_id,reader_id,status,borrowed_at,due_at,returned_at FROM "
                    "borrow_records WHERE id=?") +
            (lock ? " FOR UPDATE" : ""),
        id));
}

Json::Value Repository::loans(const Input &in, const std::string &reader) {
    auto p = Validator::pagination(in);
    auto status = Validator::query(in, "status");
    auto overdue = Validator::query(in, "overdue");

    require(status.empty() || status == "active" || status == "returned", 400, "BAD_REQUEST",
            "Invalid loan status");
    require(overdue.empty() || overdue == "true" || overdue == "false", 400, "BAD_REQUEST",
            "Invalid overdue flag");

    std::string where = "WHERE (?='' OR l.reader_id=?) AND (?='' OR l.status=?) "
                        "AND (?<>'true' OR (l.status='active' AND l.due_at<UTC_TIMESTAMP())) ";
    auto n = db_.execSqlSync("SELECT COUNT(*) total FROM borrow_records l " + where, reader,
                             reader, status, status, overdue)[0]["total"]
                 .as<uint64_t>();

    return Validator::pageResult(
        rowsJson(db_.execSqlSync(loanSelect + where + "ORDER BY l.id DESC LIMIT ? OFFSET ?", reader,
                                 reader, status, status, overdue, p.size, p.offset())),
        n, p);
}

std::string Repository::addLoan(const std::string &copy, const std::string &reader, int days) {
    return std::to_string(db_.execSqlSync("INSERT INTO borrow_records(copy_id,reader_id,due_at) "
                                          "VALUES(?,?,DATE_ADD(UTC_TIMESTAMP(),INTERVAL ? DAY))",
                                          copy, reader, days)
                              .insertId());
}

void Repository::returnLoan(const std::string &id) {
    db_.execSqlSync(
        "UPDATE borrow_records SET status='returned',returned_at=UTC_TIMESTAMP() WHERE id=?", id);
}

Json::Value Repository::sessionUser(const std::string &digest) {
    auto r = db_.execSqlSync("SELECT u.* FROM sessions s JOIN users u ON u.id=s.user_id WHERE "
                             "s.token_hash=? AND s.expires_at>UTC_TIMESTAMP() AND u.is_active=1",
                             digest);

    require(!r.empty(), 401, "UNAUTHENTICATED", "Invalid or expired credentials");
    return rowJson(r[0]);
}

void Repository::addSession(const std::string &digest, const std::string &user, int seconds) {
    db_.execSqlSync("DELETE FROM sessions WHERE expires_at<=UTC_TIMESTAMP()");
    db_.execSqlSync("INSERT INTO sessions(token_hash,user_id,expires_at) "
                    "VALUES(?,?,DATE_ADD(UTC_TIMESTAMP(),INTERVAL ? SECOND))",
                    digest, user, seconds);
}

void Repository::removeSession(const std::string &digest) {
    db_.execSqlSync("DELETE FROM sessions WHERE token_hash=?", digest);
}

void Repository::changePassword(const std::string &id, const std::string &hash) {
    db_.execSqlSync("UPDATE users SET password_hash=? WHERE id=?", hash, id);
    db_.execSqlSync("DELETE FROM sessions WHERE user_id=?", id);
}

Json::Value Repository::favorites(const Input &in, const std::string &user) {
    auto p = Validator::pagination(in);
    auto n =
        db_.execSqlSync("SELECT COUNT(*) total FROM favorites WHERE user_id=?", user)[0]["total"]
            .as<uint64_t>();

    return Validator::pageResult(
        rowsJson(db_.execSqlSync(
            bookSelect + "JOIN favorites f ON f.book_id=b.id WHERE f.user_id=? ORDER "
                         "BY f.created_at DESC,b.id DESC LIMIT ? OFFSET ?",
            user, p.size, p.offset())),
        n, p);
}

void Repository::addFavorite(const std::string &user, const std::string &book) {
    db_.execSqlSync("INSERT INTO favorites(user_id,book_id) VALUES(?,?) ON DUPLICATE KEY UPDATE "
                    "book_id=book_id",
                    user, book);
}

void Repository::removeFavorite(const std::string &user, const std::string &book) {
    db_.execSqlSync("DELETE FROM favorites WHERE user_id=? AND book_id=?", user, book);
}

Json::Value Repository::announcements(const Input &in) {
    auto p = Validator::pagination(in);
    auto n = db_.execSqlSync(
                    "SELECT COUNT(*) total FROM announcements WHERE status='published'")[0]["total"]
                 .as<uint64_t>();

    return Validator::pageResult(
        rowsJson(db_.execSqlSync("SELECT * FROM announcements WHERE status='published' ORDER BY id "
                                 "DESC LIMIT ? OFFSET ?",
                                 p.size, p.offset())),
        n, p);
}

Json::Value Repository::announcement(const std::string &id, bool lock) {
    return first(db_.execSqlSync(
        std::string("SELECT * FROM announcements WHERE id=?") + (lock ? " FOR UPDATE" : ""), id));
}

std::string Repository::addAnnouncement(const Json::Value &body, const std::string &actor) {
    return std::to_string(
        db_.execSqlSync("INSERT INTO announcements(title,body,created_by) VALUES(?,?,?)",
                        body["title"].asString(), body["body"].asString(), actor)
            .insertId());
}

void Repository::patchAnnouncement(const std::string &id, const Json::Value &body) {
    Validator::fields(body, {"title", "body"});
    patch("announcements", id, body);
}

void Repository::archiveAnnouncement(const std::string &id) {
    db_.execSqlSync("UPDATE announcements SET status='archived' WHERE id=?", id);
}

Json::Value Repository::statistics() {
    Json::Value out =
        first(db_.execSqlSync("SELECT COUNT(*) total,COALESCE(SUM(status='active'),0) "
                              "active,COALESCE(SUM(status='active' AND due_at<UTC_TIMESTAMP()),0) "
                              "overdue FROM borrow_records"));

    out["popular_books"] =
        rowsJson(db_.execSqlSync("SELECT b.id,b.title,COUNT(*) count FROM borrow_records l JOIN "
                                 "book_copies c ON c.id=l.copy_id JOIN books b ON b.id=c.book_id "
                                 "GROUP BY b.id,b.title ORDER BY count DESC,b.id LIMIT 10"));
    out["categories"] =
        rowsJson(db_.execSqlSync("SELECT b.category,COUNT(*) count FROM borrow_records l JOIN "
                                 "book_copies c ON c.id=l.copy_id JOIN books b ON b.id=c.book_id "
                                 "GROUP BY b.category ORDER BY count DESC,b.category"));
    out["book_total"] = rowJson(db_.execSqlSync(
        "SELECT COUNT(*) book_total FROM books WHERE status='active'")[0])["book_total"];
    out["reader_total"] = rowJson(db_.execSqlSync(
        "SELECT COUNT(*) reader_total FROM users WHERE role='reader'")[0])["reader_total"];
    out["book_categories"] =
        rowsJson(db_.execSqlSync("SELECT category,COUNT(*) count FROM books WHERE status='active' "
                                 "GROUP BY category ORDER BY count DESC,category"));
    return out;
}

Json::Value Repository::publicUser(Json::Value user, bool account) {
    Json::Value out;

    for (auto key : {"id", "username", "display_name"}) {
        out[key] = user[key];
    }
    if (account) {
        out["role"] = user["role"];
    }
    for (auto key : {"email", "is_active", "created_at"}) {
        out[key] = user[key];
    }

    return out;
}

} // namespace libra::backend
