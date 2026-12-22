// libracore-admin：一次性命令行工具（不是服务进程），
// 用于在空库上创建第一位管理员账号，用完即退出。
// 账号信息只从环境变量读取，不写入命令行参数或文件。
#include "AuditLog.h"
#include "Repository.h"
#include "Security.h"
#include "ServerConfig.h"

#include <future>
#include <iostream>
#include <thread>

int main() {
    using namespace libra::backend;

    try {
        AuditLog::configureSafeMode();

        Json::Value account;
        account["username"] = ServerConfig::env("LIBRA_ADMIN_USERNAME");
        account["password"] = ServerConfig::env("LIBRA_ADMIN_PASSWORD");
        account["display_name"] = ServerConfig::env("LIBRA_ADMIN_NAME", "Library administrator");
        Validator::readerFields(account, true);

        auto hash = Security::hashPassword(account["password"].asString());

        drogon::app().loadConfigJson(ServerConfig::configuration(false));

        std::promise<int> done;
        auto result = done.get_future();
        std::thread worker;

        drogon::app().registerBeginningAdvice([&] {
            worker = std::thread([&] {
                int code = 0;

                try {
                    auto db = drogon::app().getDbClient();
                    Repository repo(*db);
                    repo.addUser(account, hash, "admin");
                    std::cout << "Administrator created.\n";
                } catch (const std::exception &) {
                    std::cerr << "Administrator creation failed; check schema, connection or "
                                 "duplicate username.\n";
                    code = 1;
                }

                done.set_value(code);
                drogon::app().quit();
            });
        });

        drogon::app().run();

        if (worker.joinable()) {
            worker.join();
        }

        return result.get();
    } catch (const std::exception &) {
        std::cerr << "Provisioning failed; check required environment variables.\n";
        return 1;
    }
}
