#pragma once
#include <string>
namespace libra::backend {
std::string randomHex(size_t bytes);
std::string tokenDigest(const std::string &token);
std::string hashPassword(const std::string &password);
bool verifyPassword(const std::string &password, const std::string &encoded);
} // namespace libra::backend
