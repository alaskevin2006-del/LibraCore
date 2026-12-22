#pragma once

#include "Types.h"

namespace libra::backend {

// HTTP 服务层：路由注册、请求解析、限流、事务执行与错误响应。
// 每个请求经工作线程池在独立事务中执行，响应统一为 JSON 或 problem+json。
class HttpApiServer {
  public:
    explicit HttpApiServer(Policy policy) : policy_(policy) {}

    // 向 Drogon 注册全部路由并启动监听前的准备工作。
    void registerRoutes();

  private:
    Policy policy_;
};

} // namespace libra::backend
