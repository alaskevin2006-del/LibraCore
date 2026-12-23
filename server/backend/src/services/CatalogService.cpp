#include "services/CatalogService.h"

namespace libra::backend {

Output CatalogService::execute(const Input &in, const Principal &actor) {
    const auto &op = in.operation;
    const auto &b = in.body;

    if (op == "listBooks") {
        return {repo_.books(in)};
    }

    if (op == "getBook") {
        return {data(repo_.book(in.id))};
    }

    if (op == "listCopies") {
        repo_.book(in.id);
        return {repo_.copies(in.id, Validator::pagination(in))};
    }

    if (op == "getCopy") {
        return {data(repo_.copy(in.id))};
    }

    requireAdmin(actor);

    if (op == "stats") {
        return {data(repo_.statistics())};
    }

    if (op == "exportAllBooks") {
        return {data(repo_.exportBooks())};
    }

    if (op == "exportBooks") {
        return {repo_.books(in)};
    }

    if (op == "importBooks") {
        Validator::fields(b, {"books"});
        require(b["books"].isArray() && !b["books"].empty() && b["books"].size() <= 100, 422,
                "VALIDATION_FAILED", "Import requires 1..100 books");

        // 整批先校验，再开始第一条写入；事务同时覆盖唯一约束失败。
        for (const auto &book : b["books"]) {
            Validator::bookFields(book, true);
        }

        Json::Value out(Json::arrayValue);
        for (const auto &book : b["books"]) {
            out.append(repo_.book(repo_.addBook(book)));
        }

        return {data(out), 201};
    }

    if (op == "createBook") {
        Validator::bookFields(b, true);
        return {data(repo_.book(repo_.addBook(b))), 201};
    }

    if (op == "updateBook" || op == "deleteBook" || op == "createCopy") {
        auto book = repo_.book(in.id, true);

        if (op == "deleteBook") {
            repo_.archiveBook(in.id);
            return {{}, 204};
        }

        require(book["status"] == "active", 409, "RESOURCE_IN_USE", "Book is archived");

        if (op == "updateBook") {
            bookFields(b, false);
            if (!b.isMember("isbn"))
                textField(book, "isbn", 1, 20, true);
            repo_.patchBook(in.id, b);
            return {data(repo_.book(in.id))};
        }

        Validator::fields(b, {"barcode"});
        Validator::textField(b, "barcode", 1, 64, true);
        return {data(repo_.copy(repo_.addCopy(in.id, b["barcode"].asString()))), 201};
    }

    auto copy = repo_.copy(in.id);
    repo_.book(copy["book_id"].asString(), true);
    copy = repo_.copy(in.id, true);

    if (op == "updateCopy") {
        Validator::fields(b, {"barcode"});
        Validator::textField(b, "barcode", 1, 64, true);
        repo_.patchCopy(in.id, b["barcode"].asString());
        return {data(repo_.copy(in.id))};
    }

    require(op == "deleteCopy", 404, "RESOURCE_NOT_FOUND", "Unknown operation");
    require(copy["status"] != "borrowed", 409, "RESOURCE_IN_USE", "Copy is borrowed");
    repo_.copyStatus(in.id, "retired");
    return {{}, 204};
}

} // namespace libra::backend
