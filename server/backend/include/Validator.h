#pragma once

#include "Types.h"

#include <set>

namespace libra::backend {

// 请求校验器：集中所有输入校验与分页规则，全部为无状态静态方法。
// 校验失败一律抛出 Problem，由 HTTP 层统一转成错误响应。
class Validator {
  public:
    // 统计 UTF-8 字符串的字符数（不是字节数），非法编码直接拒绝。
    static size_t textLength(const std::string &value);
    static std::string trim(const std::string &value);

    // 校验路径 ID 必须是 BIGINT 范围内的正整数字符串。
    static void identifier(const std::string &value);

    // 校验请求体是 JSON 对象，且只包含白名单内的字段。
    static void fields(const Json::Value &body, std::initializer_list<const char *> allowed,
                       bool nonempty = true);

    // 校验单个字符串字段的存在性、长度与空白内容。
    static void textField(const Json::Value &body, const char *key, size_t min, size_t max,
                          bool required = false, bool nullable = false);

    // 书目字段整组校验（create 表示新增，否则为编辑）。
    static void bookFields(const Json::Value &body, bool create);

    // 读者字段整组校验（create 表示新增，否则为编辑）。
    static void readerFields(const Json::Value &body, bool create);

    // 读取查询参数，不存在时返回空串。
    static std::string query(const Input &in, const std::string &key);

    // 解析并校验分页参数。
    static Page pagination(const Input &in);

    // 组装 {data, meta} 分页响应。
    static Json::Value pageResult(Json::Value rows, uint64_t count, const Page &page);
};

} // namespace libra::backend
