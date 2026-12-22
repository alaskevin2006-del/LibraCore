#pragma once

#include "AuthService.h"
#include "CatalogService.h"
#include "LoanService.h"
#include "ReaderService.h"

namespace libra::backend {

// API 门面：请求的公共校验、会话认证与业务域分发。
// 不承载具体业务，只把请求交给对应领域的专职服务类。
class ApiService {
  public:
    ApiService(Repository &repo, const Policy &policy)
        : repo_(repo), policy_(policy), auth_(repo, policy), catalog_(repo, policy),
          loans_(repo, policy), readers_(repo, policy) {}

    // 执行一次请求：公共校验 → 认证 → 分发到对应业务服务。
    Output execute(const Input &in);

  private:
    Repository &repo_;
    const Policy &policy_;
    AuthService auth_;
    CatalogService catalog_;
    LoanService loans_;
    ReaderService readers_;

    // 用 Bearer token 换取调用者身份；无效或过期抛 401。
    Principal authenticate(const Input &in);
};

} // namespace libra::backend
