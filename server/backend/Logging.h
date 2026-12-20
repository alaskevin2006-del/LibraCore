#pragma once
#include <iostream>
#include <mutex>
#include <trantor/utils/Logger.h>
namespace libra::backend {
inline void configureSafeLogging() {
    // Drogon 1.9.11 logs SQL with bound values on failure. Never forward raw diagnostics.
    trantor::Logger::setOutputFunction([](const char *, const uint64_t) {}, [] {});
}
inline void audit(const std::string &trace, const std::string &code) {
    static std::mutex mutex;
    std::lock_guard<std::mutex> lock(mutex);
    std::cerr << "request=" << trace << " code=" << code << '\n';
}
} // namespace libra::backend
