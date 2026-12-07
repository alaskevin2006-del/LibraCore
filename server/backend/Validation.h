#pragma once
#include "Types.h"
#include <set>
namespace libra::backend {
size_t textLength(const std::string &value);
void identifier(const std::string &value);
void fields(const Json::Value &body, std::initializer_list<const char *> allowed,
            bool nonempty = true);
void textField(const Json::Value &body, const char *key, size_t min, size_t max,
               bool required = false, bool nullable = false);
void bookFields(const Json::Value &body, bool create);
void readerFields(const Json::Value &body, bool create);
std::string query(const Input &, const std::string &key);
struct Page {
    unsigned number = 1, size = 20;
    uint64_t offset() const {
        return uint64_t(number - 1) * size;
    }
};
Page pagination(const Input &);
Json::Value pageResult(Json::Value rows, uint64_t count, const Page &page);
} // namespace libra::backend
