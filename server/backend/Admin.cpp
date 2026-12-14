#include "Config.h"
#include "Logging.h"
#include "Repository.h"
#include "Security.h"
#include <future>
#include <iostream>
#include <thread>
int main() {
    using namespace libra::backend;
    try {
        configureSafeLogging();
        Json::Value account;
        account["username"] = env("LIBRA_ADMIN_USERNAME");
        account["password"] = env("LIBRA_ADMIN_PASSWORD");
        account["display_name"] = env("LIBRA_ADMIN_NAME", "Library administrator");
        readerFields(account, true);
        auto hash = hashPassword(account["password"].asString());
        drogon::app().loadConfigJson(configuration(false));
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
        if (worker.joinable())
            worker.join();
        return result.get();
    } catch (const std::exception &) {
        std::cerr << "Provisioning failed; check required environment variables.\n";
        return 1;
    }
}
