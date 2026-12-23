#include "Security.h"
#include "Validation.h"
#include <iostream>
#include <stdexcept>
using namespace libra::backend;
void check(bool ok) {
  if (!ok)
    throw std::runtime_error("Unit assertion failed");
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
  check(textLength("中文abc") == 5);
  rejects([] { textLength(std::string("\xff")); });
  rejects([] { textLength(std::string("a\0b", 3)); });
  identifier("9007199254740993");
  rejects([] { identifier("01"); });
  rejects([] { identifier("9223372036854775808"); });
  Input in;
  in.query = {{"page", "2147483647"}, {"page_size", "100"}};
  rejects([&] { pagination(in); });
  Json::Value b;
  b["title"] = "书";
  b["author"] = "作者";
  rejects([&] { bookFields(b, true); });
  bookFields(b, false);
  b["isbn"] = Json::nullValue;
  rejects([&] { bookFields(b, false); });
  b["isbn"] = "   ";
  rejects([&] { bookFields(b, true); });
  b["isbn"] = "TEST-01";
  b["published_on"] = "2024-02-29";
  bookFields(b, true);
  b["published_on"] = "2023-02-29";
  rejects([&] { bookFields(b, true); });
  b.removeMember("published_on");
  b["total_copies"] = 3;
  rejects([&] { bookFields(b, true); });
  auto h = hashPassword("unit-password-only");
  check(verifyPassword("unit-password-only", h));
  check(!verifyPassword("wrong-password", h));
  check(h != hashPassword("unit-password-only"));
  check(!verifyPassword("x", "malformed"));
  auto token = randomHex(32);
  check(token.size() == 64 && tokenDigest(token).size() == 64 &&
        token != tokenDigest(token));
  std::cout << "Validation, password and token checks passed\n";
}
