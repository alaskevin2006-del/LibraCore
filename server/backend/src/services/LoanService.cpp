#include "services/LoanService.h"

namespace libra::backend {

Output LoanService::execute(const Input &in, const Principal &actor) {
    const auto &op = in.operation;
    const auto &b = in.body;

    if (op == "listLoans" || op == "myLoans") {
        std::string reader = actor.id;

        if (op == "listLoans") {
            requireAdmin(actor);
            reader = Validator::query(in, "reader_id");

            if (!reader.empty()) {
                Validator::identifier(reader);
            }
        } else {
            // 读者只能查询自己的借阅记录。
            require(!in.query.count("reader_id"), 403, "PERMISSION_DENIED",
                    "Cannot filter another reader");
        }

        return {repo_.loans(in, reader)};
    }

    if (op == "createLoan") {
        Validator::fields(b, {"copy_id", "reader_id"});
        Validator::textField(b, "copy_id", 1, 19, true);
        Validator::identifier(b["copy_id"].asString());

        std::string reader = actor.id;

        if (actor.role == "admin") {
            Validator::textField(b, "reader_id", 1, 19, true);
            reader = b["reader_id"].asString();
            Validator::identifier(reader);
        } else {
            require(!b.isMember("reader_id"), 422, "VALIDATION_FAILED",
                    "Readers must omit reader_id");
        }

        auto copy = repo_.copy(b["copy_id"].asString());
        auto book = repo_.book(copy["book_id"].asString(), true);
        auto user = repo_.user(reader, true);
        copy = repo_.copy(b["copy_id"].asString(), true);

        require(user["role"] == "reader" && user["is_active"].asBool(), 409, "READER_INACTIVE",
                "Reader is not active");
        require(book["status"] == "active" && copy["status"] == "available", 409,
                "COPY_UNAVAILABLE", "Copy is unavailable");
        require(repo_.activeLoans(reader) < static_cast<unsigned>(policy_.loanLimit), 409,
                "LOAN_LIMIT_REACHED", "Reader loan limit reached");

        repo_.copyStatus(copy["id"].asString(), "borrowed");
        auto id = repo_.addLoan(copy["id"].asString(), reader, policy_.loanDays);
        return {data(repo_.loan(id)), 201};
    }

    auto loan = repo_.loan(in.id);
    requireOwnerOrAdmin(actor, loan);

    if (op == "getLoan") {
        return {data(loan)};
    }

    require(op == "returnLoan", 404, "RESOURCE_NOT_FOUND", "Unknown operation");

    auto copy = repo_.copy(loan["copy_id"].asString());
    repo_.book(copy["book_id"].asString(), true);
    repo_.user(loan["reader_id"].asString(), true);
    copy = repo_.copy(loan["copy_id"].asString(), true);
    loan = repo_.loan(in.id, true);
    requireOwnerOrAdmin(actor, loan);

    require(loan["status"] == "active", 409, "ALREADY_RETURNED",
            "Loan has already been returned");
    require(copy["status"] == "borrowed", 409, "INCONSISTENT_STATE",
            "Copy and loan state disagree");

    repo_.returnLoan(in.id);
    repo_.copyStatus(copy["id"].asString(), "available");
    return {data(repo_.loan(in.id))};
}

} // namespace libra::backend
