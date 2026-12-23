#include "Validator.h"

#include "CoverStorage.h"

#include <charconv>
#include <cctype>
#include <limits>
#include <regex>

namespace libra::backend {

size_t Validator::textLength(const std::string &value) {
    size_t count = 0;

    for (size_t i = 0; i < value.size(); ++count) {
        auto lead = static_cast<unsigned char>(value[i++]);
        unsigned n, code;

        if (lead < 0x80) {
            n = 0;
            code = lead;
        } else if (lead >= 0xc2 && lead <= 0xdf) {
            n = 1;
            code = lead & 31;
        } else if (lead >= 0xe0 && lead <= 0xef) {
            n = 2;
            code = lead & 15;
        } else if (lead >= 0xf0 && lead <= 0xf4) {
            n = 3;
            code = lead & 7;
        } else {
            throw Problem(422, "VALIDATION_FAILED", "Invalid UTF-8");
        }

        require(i + n <= value.size(), 422, "VALIDATION_FAILED", "Invalid UTF-8");

        for (unsigned j = 0; j < n; ++j) {
            auto c = static_cast<unsigned char>(value[i++]);
            require((c & 0xc0) == 0x80, 422, "VALIDATION_FAILED", "Invalid UTF-8");
            code = (code << 6) | (c & 63);
        }

        // 拒绝过长编码、超范围码点、代理区与 NUL。
        require(!((n == 1 && code < 128) || (n == 2 && code < 2048) || (n == 3 && code < 65536) ||
                  code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff) || code == 0),
                422, "VALIDATION_FAILED", "Invalid UTF-8");
    }

    return count;
}

// 对话和昵称允许中英文输入法产生的空白，密码不做裁剪。
std::string Validator::trim(const std::string &value) {
    size_t first = 0, end = value.size();
    while (first < end) {
        if (value.compare(first, 3, "　") == 0) {
            first += 3;
        } else if (std::isspace(static_cast<unsigned char>(value[first]))) {
            ++first;
        } else if (end - first >= 3 && value.compare(end - 3, 3, "　") == 0) {
            end -= 3;
        } else if (std::isspace(static_cast<unsigned char>(value[end - 1]))) {
            --end;
        } else {
            break;
        }
    }
    return value.substr(first, end - first);
}

void Validator::identifier(const std::string &value) {
    int64_t id = 0;
    auto r = std::from_chars(value.data(), value.data() + value.size(), id);

    require(!value.empty() && value[0] != '0' && r.ec == std::errc() &&
                r.ptr == value.data() + value.size() && id > 0,
            400, "BAD_REQUEST", "ID must be a positive decimal string within BIGINT range");
}

void Validator::fields(const Json::Value &body, std::initializer_list<const char *> allowed,
                       bool nonempty) {
    require(body.isObject() && (!nonempty || !body.empty()), 422, "VALIDATION_FAILED",
            "Expected a nonempty JSON object");

    std::set<std::string> names(allowed.begin(), allowed.end());

    for (const auto &name : body.getMemberNames()) {
        if (!names.count(name)) {
            throw Problem(422, "VALIDATION_FAILED", "Unknown or read-only field", "/" + name);
}
void textField(const Json::Value &body, const char *key, size_t min, size_t max, bool required,
               bool nullable) {
    if (!body.isMember(key)) {
        if (!required)
            return;
        throw Problem(422, "VALIDATION_FAILED", "Required field missing", std::string("/") + key);
    }
    const auto &v = body[key];
    if (nullable && v.isNull())
        return;
    if (!v.isString())
        throw Problem(422, "VALIDATION_FAILED", "Expected a string", std::string("/") + key);
    auto s = v.asString();
    auto n = textLength(s);
    if (n < min || n > max || (min && s.find_first_not_of(" \t\r\n") == std::string::npos))
        throw Problem(422, "VALIDATION_FAILED", "String length or content is invalid",
                      std::string("/") + key);
}
void bookFields(const Json::Value &b, bool create) {
    fields(b, {"isbn", "title", "author", "publisher", "category", "published_on", "description", "cover_url"});
    if (b.isMember("cover_url")) {
        require(create || !b["cover_url"].isNull(), 422, "VALIDATION_FAILED", "Expected an uploaded cover");
        if (!b["cover_url"].isNull()) {
            textField(b, "cover_url", 1, 2048, false);
            validateCoverUrl(b["cover_url"].asString());
        }
    }
}

void Validator::textField(const Json::Value &body, const char *key, size_t min, size_t max,
                          bool required, bool nullable) {
    if (!body.isMember(key)) {
        if (!required) {
            return;
        }
        throw Problem(422, "VALIDATION_FAILED", "Required field missing", std::string("/") + key);
    }

    const auto &v = body[key];

    if (nullable && v.isNull()) {
        return;
    }
    if (!v.isString()) {
        throw Problem(422, "VALIDATION_FAILED", "Expected a string", std::string("/") + key);
    }

    auto s = v.asString();
    auto n = textLength(s);

    if (n < min || n > max || (min && s.find_first_not_of(" \t\r\n") == std::string::npos)) {
        throw Problem(422, "VALIDATION_FAILED", "String length or content is invalid",
                      std::string("/") + key);
    }
}

void Validator::bookFields(const Json::Value &b, bool create) {
    fields(b, {"isbn", "title", "author", "publisher", "category", "published_on", "description",
               "cover_url"});

    // 新增和编辑都允许设置封面；null 表示清除封面。
    if (b.isMember("cover_url") && !b["cover_url"].isNull()) {
        textField(b, "cover_url", 1, 2048, false);
        CoverStorage::validateCoverUrl(b["cover_url"].asString());
    }

    textField(b, "title", 1, 255, create);
    textField(b, "author", 1, 255, create);
    textField(b, "isbn", 1, 20, create);
    textField(b, "publisher", 0, 255, false, true);
    textField(b, "category", 0, 100, false, true);
    textField(b, "description", 0, 2000, false, true);
    textField(b, "published_on", 10, 10, false, true);

    if (b.isMember("published_on") && !b["published_on"].isNull()) {
        auto d = b["published_on"].asString();

        require(std::regex_match(d, std::regex("[0-9]{4}-[0-9]{2}-[0-9]{2}")), 422,
                "VALIDATION_FAILED", "Invalid date");

        int y = std::stoi(d.substr(0, 4)), m = std::stoi(d.substr(5, 2)),
            day = std::stoi(d.substr(8, 2));
        int days[] = {0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};

        if (y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)) {
            days[2] = 29;
        }

        require(y >= 1000 && m >= 1 && m <= 12 && day >= 1 && day <= days[m], 422,
                "VALIDATION_FAILED", "Invalid calendar date");
    }
}

void Validator::readerFields(const Json::Value &b, bool create) {
    if (create) {
        fields(b, {"username", "password", "display_name", "email"});
    } else {
        fields(b, {"display_name", "email", "is_active"});
    }

    if (create) {
        textField(b, "username", 1, 64, true);
        textField(b, "password", 8, 256, true);
    }

    textField(b, "display_name", 1, 100, create);
    textField(b, "email", 3, 254, false, true);

    if (b.isMember("email") && !b["email"].isNull()) {
        require(std::regex_match(b["email"].asString(), std::regex("[^@\\s]+@[^@\\s]+\\.[^@\\s]+")),
                422, "VALIDATION_FAILED", "Invalid email");
    }

    if (b.isMember("is_active")) {
        require(b["is_active"].isBool(), 422, "VALIDATION_FAILED", "is_active must be boolean");
    }
}

std::string Validator::query(const Input &in, const std::string &key) {
    auto it = in.query.find(key);
    return it == in.query.end() ? "" : it->second;
}

Page Validator::pagination(const Input &in) {
    Page p;
    const std::pair<const char *, unsigned *> parameters[] = {{"page", &p.number},
                                                              {"page_size", &p.size}};

    for (auto entry : parameters) {
        if (!in.query.count(entry.first)) {
            continue;
        }

        auto s = query(in, entry.first);
        auto r = std::from_chars(s.data(), s.data() + s.size(), *entry.second);

        require(r.ec == std::errc() && r.ptr == s.data() + s.size() && *entry.second > 0, 400,
                "BAD_REQUEST", "Invalid pagination");
    }

    require(p.size <= 100 && p.offset() <= 2147483647, 400, "BAD_REQUEST",
            "Pagination out of range");
    return p;
}

Json::Value Validator::pageResult(Json::Value rows, uint64_t count, const Page &p) {
    auto out = data(std::move(rows));
    auto &m = out["meta"];

    m["page"] = p.number;
    m["page_size"] = p.size;
    m["total"] = Json::UInt64(count);
    m["total_pages"] = Json::UInt64(count / p.size + (count % p.size != 0));
    return out;
}

} // namespace libra::backend
