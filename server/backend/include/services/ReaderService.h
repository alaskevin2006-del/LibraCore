#pragma once

#include "../Repository.h"

namespace libra::backend {

// 读者自助服务：我的收藏与图书馆公告。
class ReaderService {
  public:
    ReaderService(Repository &repo, const Policy &policy) : repo_(repo), policy_(policy) {}

    // 分发读者域操作：listFavorites/addFavorite/removeFavorite/announcements 系列。
    Output execute(const Input &in, const Principal &actor);

  private:
    Repository &repo_;
    const Policy &policy_;
};

} // namespace libra::backend
