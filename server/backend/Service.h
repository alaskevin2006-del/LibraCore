#pragma once
#include "Repository.h"
#include "Security.h"
namespace libra::backend {
class Service {
  public:
    Service(Repository &repo, Policy policy) : repo_(repo), policy_(policy) {}
    Output execute(const Input &in);

  private:
    Repository &repo_;
    Policy policy_;
    Principal authenticate(const Input &in);
    Output identity(const Input &in, const Principal &actor);
    Output catalog(const Input &in, const Principal &actor);
    Output circulation(const Input &in, const Principal &actor);
    Output readerServices(const Input &in, const Principal &actor);
    static void admin(const Principal &p) {
        require(p.role == "admin", 403, "PERMISSION_DENIED", "Administrator role required");
    }
    static void owner(const Principal &p, const Json::Value &loan) {
        require(p.role == "admin" || p.id == loan["reader_id"].asString(), 403, "PERMISSION_DENIED",
                "Loan belongs to another reader");
    }
};
} // namespace libra::backend
