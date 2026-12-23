#pragma once

#include "Types.h"

#include <charconv>
#include <cstdlib>

namespace libra::backend {

// 服务器启动配置：从环境变量读取数据库与监听参数，构造 Drogon 配置。
// 全部为静态方法；缺少必填变量或数值非法时启动失败并抛出异常。
class ServerConfig {
  public:
    // 读取环境变量；为空时回退 fallback，两者都没有则抛出异常。
    static std::string env(const char *key, const char *fallback = nullptr) {
        auto v = std::getenv(key);

        if (v && *v) {
            return v;
        }
        if (fallback) {
            return fallback;
        }

        throw std::runtime_error(std::string("Missing environment variable: ") + key);
    }

    // 读取整数配置，要求十进制且在 [1, max] 范围内。
    static int setting(const char *key, const char *fallback, int max) {
        auto s = env(key, fallback);
        int value = 0;
        auto r = std::from_chars(s.data(), s.data() + s.size(), value);

        if (r.ec != std::errc() || r.ptr != s.data() + s.size() || value < 1 || value > max) {
            throw std::runtime_error(std::string("Invalid setting: ") + key);
        }

        return value;
    }

    // 构造 Drogon 配置；listen=false 时不注册监听（供命令行工具使用）。
    static Json::Value configuration(bool listen = true) {
        Json::Value config;
        auto &db = config["db_clients"][0];

        db["name"] = "default";
        db["rdbms"] = "mysql";
        db["host"] = env("MYSQL_HOST", "127.0.0.1");
        db["port"] = setting("MYSQL_PORT", "3306", 65535);
        db["dbname"] = env("MYSQL_DATABASE", "libracore_v1");
        db["user"] = env("MYSQL_USER");
        db["passwd"] = env("MYSQL_PASSWORD");
        db["connection_number"] = 4;
        db["timeout"] = 5.0;
        db["characterSet"] = "utf8mb4";

        auto &app = config["app"];
        app["number_of_threads"] = 2;
        app["enable_session"] = false;
        app["file_types"] = Json::Value(Json::arrayValue);
        app["client_max_body_size"] = "1M";
        app["log"]["log_level"] = "WARN";
        app["log"]["log_path"] = "";

        if (listen) {
            config["listeners"][0]["address"] = env("LIBRA_BIND", "127.0.0.1");
            config["listeners"][0]["port"] = setting("LIBRA_PORT", "8080", 65535);
        }

        return config;
    }
};

} // namespace libra::backend
