#include "Security.h"

#include <array>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <stdexcept>
#include <vector>

namespace libra::backend {

namespace {

std::string hex(const unsigned char *bytes, size_t count) {
    constexpr char digits[] = "0123456789abcdef";
    std::string result;
    result.reserve(count * 2);

    for (size_t i = 0; i < count; ++i) {
        result += digits[bytes[i] >> 4];
        result += digits[bytes[i] & 15];
    }

    return result;
}

std::string derive(const std::string &password, const std::string &salt) {
    std::array<unsigned char, 32> key{};

    if (EVP_PBE_scrypt(password.data(), password.size(),
                       reinterpret_cast<const unsigned char *>(salt.data()), salt.size(), 131072,
                       8, 1, 192ULL * 1024 * 1024, key.data(), key.size()) != 1) {
        throw std::runtime_error("Password derivation failed");
    }

    auto result = hex(key.data(), key.size());
    OPENSSL_cleanse(key.data(), key.size());
    return result;
}

} // namespace

std::string Security::randomHex(size_t bytes) {
    std::vector<unsigned char> buffer(bytes);

    if (RAND_bytes(buffer.data(), static_cast<int>(bytes)) != 1) {
        throw std::runtime_error("Random source failed");
    }

    return hex(buffer.data(), buffer.size());
}

std::string Security::tokenDigest(const std::string &token) {
    std::array<unsigned char, EVP_MAX_MD_SIZE> digest{};
    unsigned length = 0;

    if (EVP_Digest(token.data(), token.size(), digest.data(), &length, EVP_sha256(), nullptr) !=
        1) {
        throw std::runtime_error("Digest failed");
    }

    return hex(digest.data(), length);
}

std::string Security::hashPassword(const std::string &password) {
    auto salt = randomHex(16);
    return "scrypt-v1$" + salt + "$" + derive(password, salt);
}

bool Security::verifyPassword(const std::string &password, const std::string &encoded) {
    // 固定版本、成本与长度，防止攻击者控制资源参数。
    if (encoded.size() != 107 || encoded.substr(0, 10) != "scrypt-v1$" || encoded[42] != '$') {
        return false;
    }

    auto actual = derive(password, encoded.substr(10, 32));
    return CRYPTO_memcmp(actual.data(), encoded.data() + 43, 64) == 0;
}

} // namespace libra::backend
