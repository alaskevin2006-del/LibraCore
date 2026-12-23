#pragma once

#include "../Repository.h"

namespace libra::backend {

// 身份与账号服务：登录/注销、个人资料、修改密码、读者账号管理。
class AuthService {
  public:
    AuthService(Repository &repo, const Policy &policy) : repo_(repo), policy_(policy) {}

    // 分发身份域操作：login/logout/me/updateMe/changePassword/listReaders 等。
    Output execute(const Input &in, const Principal &actor);

  private:
    Output updateProfile(const Principal &actor, Json::Value changes);
    Output resetReaderPassword(const Input &in);

    Repository &repo_;
    const Policy &policy_;
};

} // namespace libra::backend
