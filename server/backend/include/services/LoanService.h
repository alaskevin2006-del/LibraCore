#pragma once

#include "../Repository.h"

namespace libra::backend {

// 借阅流通服务：借阅、归还、借阅记录查询，含借期与上限规则。
class LoanService {
  public:
    LoanService(Repository &repo, const Policy &policy) : repo_(repo), policy_(policy) {}

    // 分发流通域操作：listLoans/myLoans/createLoan/getLoan/returnLoan。
    Output execute(const Input &in, const Principal &actor);

  private:
    Repository &repo_;
    const Policy &policy_;
};

} // namespace libra::backend
