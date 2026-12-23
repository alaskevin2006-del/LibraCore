#include "HttpApiServer.h"

#include "AuditLog.h"
#include "CoverStorage.h"
#include "WorkerPool.h"
#include "Security.h"
#include "services/ApiService.h"
#include "services/RecommendationService.h"

#include <chrono>
#include <drogon/MultiPart.h>
#include <future>
#include <unordered_map>

namespace libra::backend {

namespace {

using Callback = std::function<void(const drogon::HttpResponsePtr &)>;

// 把业务异常转成 problem+json 响应。
void problem(const Callback &cb, const Problem &error, const std::string &path,
             const std::string &trace) {
    Json::Value b;

    b["type"] = "about:blank";
    b["status"] = error.status;
    b["code"] = error.code;
    b["title"] = error.code;
    b["detail"] = error.what();
    b["instance"] = path;
    b["trace_id"] = trace;
    if (path == "/api/v1/ai/chat") {
        b["message"] = error.what();
    }

    if (!error.pointer.empty()) {
        b["errors"][0]["pointer"] = error.pointer;
        b["errors"][0]["code"] = "INVALID_FIELD";
        b["errors"][0]["detail"] = error.what();
    }

    auto r = drogon::HttpResponse::newHttpJsonResponse(b);

    r->setStatusCode(static_cast<drogon::HttpStatusCode>(error.status));
    r->setContentTypeString("application/problem+json");
    r->addHeader("X-Request-ID", trace);
    r->addHeader("Cache-Control", "no-store");

    if (error.status == 401) {
        r->addHeader("WWW-Authenticate", "Bearer");
    }
    if (error.status == 429) {
        r->addHeader("Retry-After", "60");
    }

    AuditLog::write(trace, error.code);
    cb(r);
}

// 登录按对端 IP、AI 按会话分别计数，每分钟最多 30 次。
// 只使用对端地址，不信任可伪造的转发头。
class RateLimiter {
    struct Window {
        std::chrono::steady_clock::time_point start;
        unsigned count = 0;
    };

  public:
    bool allow(const std::string &peer) {
        std::lock_guard<std::mutex> lock(mutex_);
        auto now = std::chrono::steady_clock::now();

        for (auto it = windows_.begin(); it != windows_.end();) {
            if (now - it->second.start > std::chrono::minutes(1)) {
                it = windows_.erase(it);
            } else {
                ++it;
            }
        }

        if (!windows_.count(peer) && windows_.size() >= 4096) {
            return false;
        }

        auto &w = windows_[peer];

        if (w.count == 0) {
            w.start = now;
        }

        return ++w.count <= 30;
    }

  private:
    std::mutex mutex_;
    std::unordered_map<std::string, Window> windows_;
};

// 在事务中执行一次业务请求；仅对明确可重试的并发失败重试，
// 绝不重试无法确认是否已提交的事务。
Output transact(drogon::orm::DbClient &db, const Input &in, Policy policy,
                const std::string &trace) {
    for (int attempt = 0;; ++attempt) {
        auto completion = std::make_shared<std::promise<bool>>();
        auto future = completion->get_future();
        auto tx = db.newTransaction([completion](bool ok) { completion->set_value(ok); });

        require(bool(tx), 503, "SERVICE_UNAVAILABLE", "No database connection available");

        Output result;

        try {
            // 在事务所属的确切连接上设置时区，不是任意一条池化连接。
            // 已有宿主可全局使用 Asia/Shanghai；不要改动它们的全局时区。
            tx->execSqlSync("SET time_zone = '+00:00'");
            Repository repo(*tx);
            ApiService service(repo, policy);
            result = service.execute(in);
        } catch (const drogon::orm::SqlError &error) {
            tx->rollback();
            const std::string message = error.what();
            const bool rowChanged = message.rfind("Record has changed since last read", 0) == 0;
            const bool retryable = rowChanged || message.rfind("Deadlock found", 0) == 0 ||
                                   message.rfind("Lock wait timeout", 0) == 0 ||
                                   error.errcode() == 1020 || error.errcode() == 1213 ||
                                   error.errcode() == 1205;

            if (!retryable || attempt >= 2) {
                throw;
            }

            AuditLog::write(trace, rowChanged ? "DB_ROW_CHANGED_RETRY" : "DB_CONCURRENCY_RETRY");
            // 只有已显式回滚、未提交的语句才会重试。
            continue;
        } catch (...) {
            tx->rollback();
            throw;
        }

        tx.reset();
        require(future.wait_for(std::chrono::seconds(6)) == std::future_status::ready &&
                    future.get(),
                503, "SERVICE_UNAVAILABLE",
                "Commit could not be confirmed; query resource state before retrying");
        return result;
    }
}

void handle(const drogon::HttpRequestPtr &req, Callback cb, Input in, Policy policy) {
    const auto trace = drogon::utils::getUuid(), path = req->path();

    try {
        auto db = drogon::app().getDbClient();

        if (in.operation == "ready") {
            auto result = db->execSqlSync("SELECT version FROM schema_version WHERE version=3");
            require(!result.empty(), 503, "SERVICE_UNAVAILABLE", "Schema version is unavailable");

            Json::Value b;
            b["status"] = "ready";
            cb(drogon::HttpResponse::newHttpJsonResponse(b));
            return;
        }

        if (in.operation == "uploadCover") {
            // 上传走独立路径：multipart 解析 + 管理员认证，不入 JSON 业务管道。
            Input auth = in;
            auth.operation = "me";
            auto actor = transact(*db, auth, policy, trace);

            require(actor.body["data"]["role"] == "admin", 403, "PERMISSION_DENIED",
                    "Administrator required");
            require(req->getHeader("content-type").find("multipart/form-data") == 0, 415,
                    "UNSUPPORTED_MEDIA_TYPE", "Expected multipart/form-data");

            drogon::MultiPartParser parser;
            require(parser.parse(req) == 0 && parser.getFiles().size() == 1 &&
                        parser.getFiles()[0].getItemName() == "file" &&
                        parser.getParameters().empty(),
                    400, "BAD_REQUEST", "Expected exactly one image in field file");

            auto bytes = parser.getFiles()[0].fileContent();
            Json::Value body;
            body["data"]["cover_url"] = CoverStorage::saveCover(bytes);

            auto response = drogon::HttpResponse::newHttpJsonResponse(body);
            response->setStatusCode(drogon::k201Created);
            response->addHeader("X-Request-ID", trace);
            response->addHeader("Cache-Control", "no-store");
            AuditLog::write(trace, "uploadCover_OK");
            cb(response);
            return;
        }

        if (in.operation == "aiChat" && in.body.isObject() && in.body["message"].isString()) {
            in.body["message"] = Validator::trim(in.body["message"].asString());
        }
        auto result = transact(*db, in, policy, trace);
        if (in.operation == "aiChat") {
            static RateLimiter chatLimiter;
            require(chatLimiter.allow(Security::tokenDigest(in.token)), 429, "RATE_LIMITED",
                    "Too many AI requests");
        }
        if (in.operation == "recommendBooks" || in.operation == "aiChat") {
            // 等数据库事务结束再访问外部服务，避免长时间占用连接或事务重试重复计费。
            result = RecommendationService::recommend(in, result.body);
        }
        auto response = result.status == 204
                            ? drogon::HttpResponse::newHttpResponse()
                            : drogon::HttpResponse::newHttpJsonResponse(result.body);

        response->setStatusCode(static_cast<drogon::HttpStatusCode>(result.status));
        response->addHeader("X-Request-ID", trace);
        response->addHeader("Cache-Control", "no-store");
        if (in.operation == "exportAllBooks") {
            response->addHeader("Content-Disposition", "attachment; filename=books.json");
        }
        AuditLog::write(trace, in.operation + "_OK");
        cb(response);
    } catch (const Problem &e) {
        if (in.operation == "aiChat" && (e.status == 502 || e.status == 503)) {
            problem(cb, Problem(503, "AI_UNAVAILABLE", "小栖暂时无法回复，请稍后再试。"), path, trace);
        } else {
            problem(cb, e, path, trace);
        }
    } catch (const drogon::orm::UniqueViolation &) {
        problem(cb, Problem(409, "DUPLICATE_RESOURCE", "Unique resource already exists"), path,
                trace);
    } catch (const drogon::orm::SqlError &e) {
        if (std::string(e.what()).rfind("Deadlock found", 0) == 0) {
            AuditLog::write(trace, "DB_DEADLOCK");
        } else if (std::string(e.what()).rfind("Lock wait timeout", 0) == 0) {
            AuditLog::write(trace, "DB_LOCK_TIMEOUT");
        }

        // v1.9.11 的 MySQL 报文是不带 errno/SQLSTATE 的通用 SqlError。
        // 只检查固定的服务端消息前缀，绝不输出其中可能敏感的取值。
        if (e.errcode() == 1062 || std::string(e.what()).rfind("Duplicate entry ", 0) == 0) {
            problem(cb, Problem(409, "DUPLICATE_RESOURCE", "Unique resource already exists"),
                    path, trace);
        } else {
            problem(cb,
                    Problem(503, "SERVICE_UNAVAILABLE",
                            "Database operation failed; check resource state before retrying"),
                    path, trace);
        }
    } catch (const drogon::orm::DrogonDbException &) {
        problem(cb,
                Problem(503, "SERVICE_UNAVAILABLE",
                        "Database operation failed; retry after checking resource state"),
                path, trace);
    } catch (const std::exception &) {
        problem(cb, Problem(500, "INTERNAL_ERROR", "Unexpected server error"), path, trace);
    }
}

} // namespace

void HttpApiServer::registerRoutes() {
    auto pool = std::make_shared<WorkerPool>();
    auto limiter = std::make_shared<RateLimiter>();
    Policy policy = policy_;

    drogon::app().setCustomErrorHandler(
        [](drogon::HttpStatusCode status, const drogon::HttpRequestPtr &req) {
            drogon::HttpResponsePtr out;
            problem([&out](const auto &r) { out = r; },
                    Problem(status, status == 404 ? "RESOURCE_NOT_FOUND" : "BAD_REQUEST",
                            "HTTP request rejected"),
                    req ? req->path() : "", drogon::utils::getUuid());
            return out;
        });

    drogon::app().registerHandler("/health",
                                  [](const drogon::HttpRequestPtr &, Callback &&cb) {
                                      Json::Value b;
                                      b["status"] = "ok";
                                      cb(drogon::HttpResponse::newHttpJsonResponse(b));
                                  },
                                  {drogon::Get});

    // 统一的路由注册入口：解析查询、认证头与 JSON 请求体后交给工作线程池。
    auto route = [pool, limiter, policy](const std::string &path, drogon::HttpMethod method,
                                         const std::string &op, bool withId = false) {
        auto dispatch = [pool, limiter, policy, op](const drogon::HttpRequestPtr &req, Callback cb,
                                                    std::string id) {
            try {
                if (op == "login" || op == "changePassword") {
                    require(limiter->allow(req->peerAddr().toIp()), 429, "RATE_LIMITED",
                            "Too many login attempts");
                }

                Input in;
                in.operation = op;
                in.id = std::move(id);

                for (const auto &p : req->getParameters()) {
                    in.query.emplace(p.first, p.second);
                }

                auto auth = req->getHeader("authorization");

                if (auth.rfind("Bearer ", 0) == 0) {
                    in.token = auth.substr(7);
                }

                if (op != "uploadCover" &&
                    (req->method() == drogon::Post || req->method() == drogon::Patch)) {
                    if (op != "returnLoan" && op != "logout") {
                        require(req->getHeader("content-type").find("application/json") == 0, 415,
                                "UNSUPPORTED_MEDIA_TYPE", "Expected application/json");
                        auto json = req->getJsonObject();
                        require(bool(json), 400, "BAD_REQUEST", "Malformed JSON");
                        in.body = *json;
                    } else {
                        require(req->body().empty(), 400, "BAD_REQUEST",
                                "This action has no request body");
                    }
                }

                require(pool->submit(
                            [req, cb, in = std::move(in), policy] { handle(req, cb, in, policy); }),
                        503, "SERVICE_UNAVAILABLE", "Request queue is full");
            } catch (const Problem &e) {
                problem(cb, e, req->path(), drogon::utils::getUuid());
            }
        };

        if (withId) {
            drogon::app().registerHandler(
                path,
                [dispatch](const drogon::HttpRequestPtr &req, Callback &&cb, std::string id) {
                    dispatch(req, std::move(cb), std::move(id));
                },
                {method});
        } else {
            drogon::app().registerHandler(
                path,
                [dispatch](const drogon::HttpRequestPtr &req, Callback &&cb) {
                    dispatch(req, std::move(cb), {});
                },
                {method});
        }
    };

    // 封面文件的匿名下载：文件名白名单校验，防路径穿越。
    drogon::app().registerHandler(
        "/media/covers/{1}",
        [](const drogon::HttpRequestPtr &req, Callback &&cb, std::string name) {
            try {
                auto path = CoverStorage::coverPath(name);
                require(std::filesystem::is_regular_file(path), 404, "RESOURCE_NOT_FOUND",
                        "Cover not found");

                auto response = drogon::HttpResponse::newFileResponse(path.string());
                response->setContentTypeString(name.substr(name.size() - 4) == ".png"
                                                   ? "image/png"
                                                   : "image/jpeg");
                response->addHeader("X-Content-Type-Options", "nosniff");
                response->addHeader("Cache-Control", "public, max-age=86400");
                cb(response);
            } catch (const Problem &e) {
                problem(cb, e, req->path(), drogon::utils::getUuid());
            } catch (const std::exception &) {
                problem(cb, Problem(500, "INTERNAL_ERROR", "Cannot read cover"), req->path(),
                        drogon::utils::getUuid());
            }
        },
        {drogon::Get});

    using namespace drogon;
    route("/api/v1/uploads/images", Post, "uploadCover");
    route("/ready", Get, "ready");
    route("/api/v1/auth/login", Post, "login");
    route("/api/v1/auth/logout", Post, "logout");
    route("/api/v1/me", Get, "me");
    route("/api/v1/me", Patch, "updateMe");
    route("/api/v1/me/nickname", Patch, "updateNickname");
    route("/api/v1/readers/{1}/password/reset", Post, "resetReaderPassword", true);
    route("/api/v1/ai/chat", Post, "aiChat");
    route("/api/v1/recommendations", Post, "recommendBooks");
    route("/api/v1/books/export/all", Get, "exportAllBooks");
    route("/api/v1/me/password", Post, "changePassword");
    route("/api/v1/me/favorites", Get, "listFavorites");
    route("/api/v1/me/favorites", Post, "addFavorite");
    route("/api/v1/me/favorites/{1}", Delete, "removeFavorite", true);
    route("/api/v1/announcements", Get, "listAnnouncements");
    route("/api/v1/announcements", Post, "createAnnouncement");
    route("/api/v1/announcements/{1}", Get, "getAnnouncement", true);
    route("/api/v1/announcements/{1}", Patch, "updateAnnouncement", true);
    route("/api/v1/announcements/{1}", Delete, "deleteAnnouncement", true);
    route("/api/books", Get, "listBooks");
    route("/api/v1/books", Get, "listBooks");
    route("/api/v1/books", Post, "createBook");
    route("/api/v1/books/import", Post, "importBooks");
    route("/api/v1/books/export", Get, "exportBooks");
    route("/api/v1/stats", Get, "stats");
    route("/api/v1/books/{1}", Get, "getBook", true);
    route("/api/v1/books/{1}", Patch, "updateBook", true);
    route("/api/v1/books/{1}", Delete, "deleteBook", true);
    route("/api/v1/books/{1}/copies", Get, "listCopies", true);
    route("/api/v1/books/{1}/copies", Post, "createCopy", true);
    route("/api/v1/copies/{1}", Get, "getCopy", true);
    route("/api/v1/copies/{1}", Patch, "updateCopy", true);
    route("/api/v1/copies/{1}", Delete, "deleteCopy", true);
    route("/api/v1/readers", Get, "listReaders");
    route("/api/v1/readers", Post, "createReader");
    route("/api/v1/readers/{1}", Get, "getReader", true);
    route("/api/v1/readers/{1}", Patch, "updateReader", true);
    route("/api/v1/readers/{1}", Delete, "deleteReader", true);
    route("/api/v1/loans", Get, "listLoans");
    route("/api/v1/loans", Post, "createLoan");
    route("/api/v1/me/loans", Get, "myLoans");
    route("/api/v1/loans/{1}", Get, "getLoan", true);
    route("/api/v1/loans/{1}/return", Post, "returnLoan", true);
}

} // namespace libra::backend
