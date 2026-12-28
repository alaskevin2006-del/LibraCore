#pragma once

#include <iostream>
#include <mutex>
#include <trantor/utils/Logger.h>

namespace libra::backend {

// 审计日志：屏蔽框架原始诊断输出（可能含 SQL 与绑定值），
// 只向外写 请求ID + 结果码 的最小审计行。
class AuditLog {
  public:
    // 关闭 Drogon 默认日志输出，避免失败 SQL 与绑定值外泄。
    static void configureSafeMode() {
        trantor::Logger::setOutputFunction([](const char *, const uint64_t) {}, [] {});
    }

    // 写一行审计日志：请求 ID 与结果码，线程安全。
    static void write(const std::string &trace, const std::string &code) {
        static std::mutex mutex;
        std::lock_guard<std::mutex> lock(mutex);
        std::cerr << "request=" << trace << " code=" << code << '\n';
    }
};

} // namespace libra::backend
