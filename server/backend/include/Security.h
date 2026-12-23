#pragma once

#include <string>

namespace libra::backend {

// 安全工具：密码哈希、令牌摘要与随机值，全部为无状态静态方法。
// 密码使用 scrypt，令牌只存 SHA-256 摘要，明文不落库。
class Security {
  public:
    // 生成指定字节数的随机十六进制字符串。
    static std::string randomHex(size_t bytes);

    // 令牌的 SHA-256 摘要（十六进制），用于会话入库。
    static std::string tokenDigest(const std::string &token);

    // 使用随机盐计算密码哈希，格式 scrypt-v1$盐$摘要。
    static std::string hashPassword(const std::string &password);

    // 校验密码与已存哈希是否匹配，参数固定防止资源攻击。
    static bool verifyPassword(const std::string &password, const std::string &encoded);
};

} // namespace libra::backend
