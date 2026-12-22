#pragma once

#include <filesystem>
#include <string>
#include <string_view>

namespace libra::backend {

// 封面存储：图片内容校验、随机命名落盘与封面地址合法性检查。
// 全部为无状态静态方法；图片目录由 LIBRA_COVER_DIR 指定。
class CoverStorage {
  public:
    // 按真实内容识别图片类型并完整解码校验，返回扩展名（.png/.jpg）。
    // 不支持的类型抛 415，损坏或超限抛 422。
    static std::string imageExtension(std::string_view bytes);

    // 把图片保存到封面目录（先写临时文件再重命名），返回公开访问地址。
    static std::string saveCover(std::string_view bytes);

    // 校验图书记录里的封面地址确实指向本服务已上传的文件。
    static void validateCoverUrl(const std::string &url);

    // 由文件名还原磁盘路径；文件名格式非法时抛 404。
    static std::filesystem::path coverPath(const std::string &name);
};

} // namespace libra::backend
