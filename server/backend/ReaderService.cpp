#include "Service.h"
namespace libra::backend {
Output Service::readerServices(const Input &in, const Principal &actor) {
    const auto &op = in.operation;
    if (op == "listFavorites")
        return {repo_.favorites(in, actor.id)};
    if (op == "addFavorite") {
        fields(in.body, {"book_id"});
        textField(in.body, "book_id", 1, 19, true);
        const auto id = in.body["book_id"].asString();
        identifier(id);
        const auto book = repo_.book(id, true);
        require(book["status"] == "active", 409, "RESOURCE_IN_USE", "Book is archived");
        repo_.addFavorite(actor.id, id);
        // Idempotent: retrying after a lost response does not create duplicate favorites.
        return {data(repo_.book(id))};
    }
    if (op == "removeFavorite") {
        repo_.removeFavorite(actor.id, in.id);
        return {{}, 204};
    }
    if (op == "listAnnouncements")
        return {repo_.announcements(in)};
    if (op == "getAnnouncement") {
        auto item = repo_.announcement(in.id);
        require(item["status"] == "published", 404, "RESOURCE_NOT_FOUND", "Announcement not found");
        return {data(item)};
    }
    admin(actor);
    if (op == "deleteAnnouncement") {
        repo_.announcement(in.id, true);
        repo_.archiveAnnouncement(in.id);
        return {{}, 204};
    }
    fields(in.body, {"title", "body"});
    textField(in.body, "title", 1, 200, op == "createAnnouncement");
    textField(in.body, "body", 1, 10000, op == "createAnnouncement");
    if (op == "createAnnouncement") {
        auto id = repo_.addAnnouncement(in.body, actor.id);
        return {data(repo_.announcement(id)), 201};
    }
    auto item = repo_.announcement(in.id, true);
    require(item["status"] == "published", 409, "RESOURCE_IN_USE", "Announcement is archived");
    repo_.patchAnnouncement(in.id, in.body);
    return {data(repo_.announcement(in.id))};
}
} // namespace libra::backend
