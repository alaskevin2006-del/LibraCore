#include "Security.h"
#include "Validator.h"

#include <iostream>
#include <stdexcept>

using namespace libra::backend;

void check(bool ok) {
    if (!ok) {
        throw std::runtime_error("Unit assertion failed");
    }
}

template <class F> void rejects(F f) {
    bool thrown = false;

    try {
        f();
    } catch (const Problem &) {
        thrown = true;
    }

    check(thrown);
}

int main() {
    check(Validator::textLength("中文abc") == 5);
    rejects([] { Validator::textLength(std::string("\xff")); });
    rejects([] { Validator::textLength(std::string("a\0b", 3)); });

    Validator::identifier("9007199254740993");
    rejects([] { Validator::identifier("01"); });
    rejects([] { Validator::identifier("9223372036854775808"); });

    Input in;
    in.query = {{"page", "2147483647"}, {"page_size", "100"}};
    rejects([&] { Validator::pagination(in); });

    Json::Value b;
    b["title"] = "书";
    b["author"] = "作者";
    b["published_on"] = "2024-02-29";
    Validator::bookFields(b, true);
    b["published_on"] = "2023-02-29";
    rejects([&] { Validator::bookFields(b, true); });
    b.removeMember("published_on");
    b["total_copies"] = 3;
    rejects([&] { Validator::bookFields(b, true); });

    auto h = Security::hashPassword("unit-password-only");
    check(Security::verifyPassword("unit-password-only", h));
    check(!Security::verifyPassword("wrong-password", h));
    check(h != Security::hashPassword("unit-password-only"));
    check(!Security::verifyPassword("x", "malformed"));

    auto token = Security::randomHex(32);
    check(token.size() == 64 && Security::tokenDigest(token).size() == 64 &&
          token != Security::tokenDigest(token));

    std::cout << "Validation, password and token checks passed\n";
}
