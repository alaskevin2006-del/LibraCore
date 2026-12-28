#pragma once

#include "../Repository.h"

namespace libra::backend {

// 书目与馆藏服务：图书查询/详情、书目与副本管理、统计、批量导入导出。
class CatalogService {
  public:
    CatalogService(Repository &repo, const Policy &policy) : repo_(repo), policy_(policy) {}

    // 分发目录域操作：listBooks/getBook/createBook/updateBook/deleteBook/listCopies 等。
    Output execute(const Input &in, const Principal &actor);

  private:
    Repository &repo_;
    const Policy &policy_;
};

} // namespace libra::backend
