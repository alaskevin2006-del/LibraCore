# 图书封面服务（待本地审查）

本分支实现《新增图书上传封面（简版）》的后端部分，不修改客户端；没有推送 GitHub，也没有更新运行中的服务器。

## 使用流程

1. 管理员使用现有 Bearer token，向 `POST /api/v1/uploads/images` 提交 multipart/form-data，只有一个名为 `file` 的文件。
2. 返回 HTTP 201 和 `{"data":{"cover_url":"https://实际地址/media/covers/随机文件名.png"}}`。
3. 新增单本图书时将该地址放入 `POST /api/v1/books` 的可选字段 `cover_url`。未选封面时无需上传，省略或传 null 即可。
4. 图书列表、详情返回 cover_url；旧图书返回 null。图片地址支持匿名 GET，响应包含 image/png 或 image/jpeg 和 nosniff。

沿用现有 problem+json 格式：未登录 401、非管理员 403、multipart 格式错误或字段错误 400、不支持的图片类型 415、损坏图片或非法封面地址 422，存储不可用 503。服务器原有请求体限制 1M 不变，超出时由框架返回 413。

文件类型由内容解码确认，不信任扩展名和客户端 MIME。PNG/JPEG 都完整解码校验；最多解码 1600 万像素以限制解压内存，不另加上传字节大小限制。服务器随机生成文件名，原始文件名不会参与路径构造。先写临时文件再重命名，未完成写入的文件不对外暴露。
新增图书仅接受本服务已存在的上传地址，不允许任意外部 URL。封面替换、删除、批量图片上传不在本期实现；PATCH cover_url 返回 422。上传后若用户取消新增或新增失败，图片保留，暂不提供清理接口。

## 本机运行与数据库迁移

- `LIBRA_PUBLIC_URL`：真实的外部 origin，例如 `https://124.221.230.69:18444`，不可带路径、查询参数或凭证；不使用客户端 Host/转发头生成地址。未配置时普通业务仍可运行，封面上传返回 503。
- `LIBRA_COVER_DIR`：图片目录，默认相对工作目录的 `media/covers`。生产环境必须指定持久化路径，并确保运行 UID 10001 可写。
- 新库执行 schema.sql、002、003 后再按需加载 seed.sql。已有 v2 库先备份，再执行 `database/v1/migrations/003_book_covers.sql` 一次；不重复初始化或执行 seed。003 为 MySQL/MariaDB DDL，应在部署维护窗口执行，不假设 ALTER 可事务回滚。
- 就绪检查要求 schema_version=3；未迁移的环境不会误报就绪。
- 两份后端 Dockerfile 增加 libpng/libjpeg；Compose 为封面配置专属持久卷。已有线上卷需要部署人员确认目录所有权，不能仅重建镜像而忽略数据迁移。
- 图片由后端显式路由 `/media/covers/{filename}` 提供，仍关闭其他通用静态文件服务。现有反向代理若只转发 `/api`，还需在后续部署时转发 `/media/covers/`。

## 本地验证

```bash
cmake -S server/backend -B build/cover-backend -DCMAKE_BUILD_TYPE=Debug
cmake --build build/cover-backend -j4
ctest --test-dir build/cover-backend --output-on-failure
LIBRA_TEST_REPORT=results-covers.json python3 tests/backend/integration.py build/cover-backend
```

开发依赖增加 libpng-dev、libjpeg-dev。测试使用隔离临时数据库和临时图片目录，覆盖迁移后的旧数据、PNG/JPEG、权限、错误格式、损坏图片、路径名、唯一文件名、HTTP 下载以及 SQL 保存和查询；完整原有后端回归一并执行。测试结果见 `tests/backend/results-covers.json`。

审核通过后再决定提交和推送到工作分支，不推 main。正式服务器发布、MySQL 8 环境和 Qt 端到端验证未包含在本次本地修改中。

## 本次实际结果

- 本地分支：`codex/book-cover-backend`；工作目录：`D:/Desktop/LibraCore/build/fullstack-worktree`。
- 编译通过；CTest 1/1 通过；完整 HTTP/SQL 回归 48 项通过，数据库为 11.8.6-MariaDB-5ubuntu0.1 from Ubuntu。
- 已验证原有借还并发、事务回滚、资料/收藏/公告/密码、封面上传和进程重启持久化；前端 diff 为空。
- Docker 镜像、生产 MySQL 8 迁移与公网部署尚未执行，本次仅本地交付。
- 未 commit、未 push，待用户检查后再决定推送非 main 分支。
