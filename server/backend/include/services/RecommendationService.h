#pragma once

#include "../Repository.h"

namespace libra::backend {

// 事务内生成书目快照，事务外请求模型。对话返回文本，结构化推荐只返回快照中的图书。
class RecommendationService {
  public:
    static Output prepare(Repository &repo, const Input &in);
    static Output recommend(const Input &in, const Json::Value &books);
};

} // namespace libra::backend
