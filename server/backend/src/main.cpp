// libracore-server：图书馆后端服务进程的主入口。
// 读取环境变量配置，注册全部 HTTP 路由后进入事件循环。
#include "AuditLog.h"
#include "HttpApiServer.h"
#include "ServerConfig.h"

#include <iostream>

int main() {
    using namespace libra::backend;

    try {
        AuditLog::configureSafeMode();
        // 进程格式化统一使用 UTC；数据库也需配置为 UTC（由部署/测试环境保证）。
        setenv("TZ", "UTC", 1);
        tzset();

        auto config = ServerConfig::configuration();
        drogon::app().loadConfigJson(config).setFileTypes({});

        Policy p;
        p.loanDays = ServerConfig::setting("LIBRA_LOAN_DAYS", "30", 365);
        p.loanLimit = ServerConfig::setting("LIBRA_LOAN_LIMIT", "5", 100);
        p.sessionSeconds = ServerConfig::setting("LIBRA_SESSION_SECONDS", "3600", 86400);

        HttpApiServer server(p);
        server.registerRoutes();
        drogon::app().run();
    } catch (const std::exception &) {
        std::cerr << "Startup failed; check database and policy environment settings.\n";
        return 1;
    }
}
