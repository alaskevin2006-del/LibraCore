#pragma once
#include <filesystem>
#include <string>
#include <string_view>
namespace libra::backend {
std::string imageExtension(std::string_view bytes);
std::filesystem::path coverPath(const std::string &name);
std::string saveCover(std::string_view bytes);
void validateCoverUrl(const std::string &url);
}
