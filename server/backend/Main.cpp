#include "Config.h"
#include "HttpApi.h"
#include "Logging.h"
#include <iostream>
int main() {
    using namespace libra::backend;
    try {
        configureSafeLogging();
        // UTC applies to process formatting. Database also must be configured UTC (deployment/test
        // harness).
        setenv("TZ", "UTC", 1);
        tzset();
        auto config = configuration();
        drogon::app().loadConfigJson(config).setFileTypes({});
        Policy p;
        p.loanDays = setting("LIBRA_LOAN_DAYS", "30", 365);
        p.loanLimit = setting("LIBRA_LOAN_LIMIT", "5", 100);
        p.sessionSeconds = setting("LIBRA_SESSION_SECONDS", "3600", 86400);
        registerApi(p);
        drogon::app().run();
    } catch (const std::exception &) {
        std::cerr << "Startup failed; check database and policy environment settings.\n";
        return 1;
    }
}
