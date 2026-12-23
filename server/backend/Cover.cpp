#include "Cover.h"
#include "Config.h"
#include "Security.h"
#include <drogon/drogon.h>
#include <png.h>
#include <jpeglib.h>
#include <csetjmp>
#include <fstream>
#include <regex>
#include <vector>

namespace libra::backend {
namespace {
constexpr unsigned long long maxPixels = 16000000; // Bound decoded memory, not upload bytes.
struct JpegError { jpeg_error_mgr base; std::jmp_buf jump; bool warned = false; };
void jpegError(j_common_ptr c) { std::longjmp(reinterpret_cast<JpegError *>(c->err)->jump, 1); }
void jpegMessage(j_common_ptr c, int level) {
    if (level < 0) reinterpret_cast<JpegError *>(c->err)->warned = true;
}
bool validJpeg(std::string_view bytes) {
    jpeg_decompress_struct c{}; JpegError error{};
    std::vector<unsigned char> row;
    c.err = jpeg_std_error(&error.base);
    error.base.error_exit = jpegError; error.base.emit_message = jpegMessage;
    if (setjmp(error.jump)) { jpeg_destroy_decompress(&c); return false; }
    jpeg_create_decompress(&c);
    jpeg_mem_src(&c, reinterpret_cast<const unsigned char *>(bytes.data()), bytes.size());
    jpeg_read_header(&c, TRUE);
    if (!c.image_width || !c.image_height ||
        static_cast<unsigned long long>(c.image_width)*c.image_height > maxPixels) {
        jpeg_destroy_decompress(&c); return false;
    }
    jpeg_start_decompress(&c);
    row.resize(c.output_width*c.output_components);
    while (c.output_scanline < c.output_height) {
        JSAMPROW ptr = row.data(); jpeg_read_scanlines(&c, &ptr, 1);
    }
    jpeg_finish_decompress(&c); jpeg_destroy_decompress(&c);
    return !error.warned;
}
std::string publicBase() {
    auto base = env("LIBRA_PUBLIC_URL", "");
    static const std::regex origin(R"(^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?$)");
    while (!base.empty() && base.back() == '/') base.pop_back();
    require(std::regex_match(base, origin), 503, "SERVICE_UNAVAILABLE", "Configure LIBRA_PUBLIC_URL for cover uploads");
    return base;
}
}
std::string imageExtension(std::string_view bytes) {
    if (bytes.size() >= 8 && png_sig_cmp(reinterpret_cast<const unsigned char *>(bytes.data()), 0, 8) == 0) {
        png_image image{}; image.version = PNG_IMAGE_VERSION;
        bool valid = png_image_begin_read_from_memory(&image, bytes.data(), bytes.size());
        if (valid && image.width && image.height &&
            static_cast<unsigned long long>(image.width)*image.height <= maxPixels) {
            image.format = PNG_FORMAT_RGBA;
            std::vector<unsigned char> decoded(PNG_IMAGE_SIZE(image));
            valid = png_image_finish_read(&image, nullptr, decoded.data(), 0, nullptr);
        } else valid = false;
        png_image_free(&image);
        require(valid, 422, "VALIDATION_FAILED", "Invalid PNG or excessive decoded dimensions");
        return ".png";
    }
    if (bytes.size() >= 3 && static_cast<unsigned char>(bytes[0]) == 0xff &&
        static_cast<unsigned char>(bytes[1]) == 0xd8 && static_cast<unsigned char>(bytes[2]) == 0xff) {
        require(validJpeg(bytes), 422, "VALIDATION_FAILED", "Invalid JPEG or excessive decoded dimensions");
        return ".jpg";
    }
    throw Problem(415, "UNSUPPORTED_MEDIA_TYPE", "Only JPEG and PNG images are supported");
}
std::filesystem::path coverPath(const std::string &name) {
    static const std::regex pattern(R"(^[0-9a-f]{32}\.(png|jpg)$)");
    require(std::regex_match(name, pattern), 404, "RESOURCE_NOT_FOUND", "Cover not found");
    return std::filesystem::path(env("LIBRA_COVER_DIR", "media/covers"))/name;
}
std::string saveCover(std::string_view bytes) {
    auto base = publicBase();
    auto name = randomHex(16) + imageExtension(bytes);
    auto path = coverPath(name), pending = path; pending += ".tmp";
    try {
        std::filesystem::create_directories(path.parent_path());
        std::ofstream file(pending, std::ios::binary | std::ios::trunc);
        file.write(bytes.data(), static_cast<std::streamsize>(bytes.size()));
        file.close();
        require(bool(file), 503, "SERVICE_UNAVAILABLE", "Cannot store cover");
        std::filesystem::rename(pending, path);
    } catch (...) {
        std::error_code error; std::filesystem::remove(pending, error);
        throw Problem(503, "SERVICE_UNAVAILABLE", "Cannot store cover");
    }
    return base + "/media/covers/" + name;
}
void validateCoverUrl(const std::string &url) {
    const auto prefix = publicBase() + "/media/covers/";
    require(url.rfind(prefix, 0) == 0, 422, "VALIDATION_FAILED", "Use an uploaded cover URL");
    auto name = url.substr(prefix.size());
    // Invalid names are validation errors on writes, rather than download 404s.
    static const std::regex pattern(R"(^[0-9a-f]{32}\.(png|jpg)$)");
    require(std::regex_match(name, pattern) && std::filesystem::is_regular_file(coverPath(name)),
            422, "VALIDATION_FAILED", "Uploaded cover does not exist");
}
}
