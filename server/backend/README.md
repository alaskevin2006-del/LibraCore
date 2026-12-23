> 本地封面补全版本要求 schema_version=3；先执行 `database/v1/migrations/003_book_covers.sql`，并配置 `LIBRA_PUBLIC_URL` 与可写、持久化的 `LIBRA_COVER_DIR`。详见 [封面服务交付记录](../../docs/reports/book-covers.md)。

# LibraCore 完整后端 v1

**公网已部署（2026-12-07）**：`https://124.221.230.69:18444`。准确路径、账号交付方式及迁移/验收记录见 [服务器交付报告](../../docs/reports/backend-deployment-20261207.md)。

本目录是 LKX + ZYJ 的完整业务实现。第八周源文件已归档至 `archive/week8-backend/`（含历史构建说明），不再参与构建。新服务只使用 `database/v1/schema.sql`，不能连接旧表结构。

## 目录结构与类职责

```text
server/backend/
├── CMakeLists.txt          # 构建配置：共享库 + 两个可执行目标
├── include/                # 全部头文件
│   ├── Types.h             #   Problem/Input/Output/Principal/Policy/Page 公共类型
│   ├── Validator.h         #   请求校验与分页（静态方法）
│   ├── Security.h          #   密码哈希、令牌摘要、随机值（静态方法）
│   ├── ServerConfig.h      #   环境变量与 Drogon 配置构造（静态方法）
│   ├── CoverStorage.h      #   封面图片校验与落盘（静态方法）
│   ├── AuditLog.h          #   脱敏审计日志（静态方法）
│   ├── Repository.h        #   数据访问：全部参数化 SQL
│   ├── WorkerPool.h        #   有界任务队列的工作线程池
│   ├── HttpApiServer.h     #   HTTP 路由、解析、限流与事务执行
│   └── services/           #   业务服务层
│       ├── ApiService.h    #     门面：公共校验、认证、按域分发
│       ├── AuthService.h   #     登录/会话/个人资料/读者账号
│       ├── CatalogService.h#     书目/副本/统计/导入导出
│       ├── LoanService.h   #     借阅与归还
│       ├── ReaderService.h #     收藏与公告
│       └── RecommendationService.h # 书目快照和 AI 推荐
└── src/                    # 全部实现文件（与 include 同名对应）
    ├── main.cpp            # libracore-server 主入口（唯一服务进程入口）
    ├── admin_main.cpp      # libracore-admin 一次性管理员工具入口（非服务进程）
    └── services/           # 业务服务实现
```

依赖方向：入口 → HttpApiServer → ApiService（门面）→ 领域服务 → Repository → 数据库。工具类（Validator/Security/ServerConfig/CoverStorage/AuditLog）无状态，被各层共享调用，不反向依赖业务层。

## 账号与 AI 推荐

以下接口都使用 Bearer 令牌。沿用现有表结构，无须迁移。字段及错误响应见 [OpenAPI](../../api/backend-v1.yaml)。

| 接口 | 调用者与请求示例 | 成功结果 |
|---|---|---|
| `PATCH /api/v1/me` | 本人，`{"display_name":"小栖读者"}` | 200，返回 `data.display_name`，昵称去掉首尾空白后 1–100 字 |
| `POST /api/v1/me/password` | 本人，`current_password` 和 `new_password` | 204，撤销所有会话，须重新登录 |
| `POST /api/v1/ai/chat` | 登录用户，`{"message":"想读中国现代文学，从哪本书开始？"}` | 200，`data.reply` 是完整纯文本。只发送本次问题，去除首尾空白后 1–2000 字 |
| `PATCH /api/v1/me/nickname` | 本人，`{"nickname":"山海"}` | 200，返回账号资料，昵称为 `data.display_name`。不更改登录名 |
| `POST /api/v1/readers/{reader_id}/password/reset` | 管理员，`{"new_password":"<新的密码>"}`，8–256 字符 | 204，撤销目标读者全部会话，保留启停状态。管理员账号不可作为重置目标 |
| `GET /api/v1/books/export/all` | 管理员，无请求体 | 200，下载 `books.json`，data 是全部在架书目。原 `/books/export` 保持分页 |
| `POST /api/v1/recommendations` | 登录用户，`{"query":"适合初学者的数据库教材","limit":3}` | 200，data 为推荐顺序的书目数组。无匹配则为空。query 最长 500 字符，limit 为 1–10，默认 5 |

[推荐服务](src/services/RecommendationService.cpp) 使用兼容 Chat Completions 的接口。在后端运行环境设置以下变量并重启进程。密钥仅由服务端持有，不写入源码。未配置时，普通业务与书目导出仍可用。

| 环境变量 | 用途 |
|---|---|
| `LIBRA_AI_ENDPOINT` | 完整 HTTPS 请求地址，含路径，例如 `https://api.deepseek.com/chat/completions`。本地模拟允许 `http://127.0.0.1:端口/路径` |
| `LIBRA_AI_MODEL` | 服务商提供的模型名称，如 deepseek-v4-flash |
| `LIBRA_AI_API_KEY` | 服务商的 Bearer 密钥 |

推荐请求在数据库事务内读取在架书目。事务结束后，将用户输入、推荐数量和每本书的 ID、标题、作者、分类、简介发给模型。不会自动附带用户资料、借阅记录或会话令牌。模型应返回 `{"book_ids":["2","1"]}` 形式的 JSON 文本。服务端忽略重复及未知 ID，只用本次快照生成返回值。实际借阅仍需重新确认库存。

小栖对话复用书目快照，额外提供每本书的可借数量，不接收历史。每个会话每分钟最多 30 次，超频、模型限流或繁忙返回 429，模型不可用或回复为空返回 503（AI_UNAVAILABLE），超时返回 504。DeepSeek 使用非流式、非思考模式。

对话与推荐单次最多 1000 本，用户消息 JSON 上限 256 KiB。以下为结构化推荐的错误约定。超出返回 503 `CATALOG_TOO_LARGE`，不会只推荐第一页。每个进程同时允许一次模型请求，忙时返回 503 `AI_BUSY`。未配置返回 503 `AI_NOT_CONFIGURED`，模型出错或结果无效返回 502，等待超过 10 秒返回 504。导出接口不受推荐限制。

## 构建与验证

Linux/WSL，C++17、CMake、Drogon 1.9.11（MySQL 驱动）、OpenSSL 3、JsonCpp、UUID、zlib、MariaDB/MySQL 客户端库。依赖构建步骤见 `deploy/Dockerfile.backend`。

从仓库根目录执行：

```bash
cmake -S server/backend -B build/backend -DCMAKE_BUILD_TYPE=Release
cmake --build build/backend -j2
ctest --test-dir build/backend --output-on-failure
python3 tests/backend/integration.py build/backend
```

集成测试自动创建独立临时数据库、随机密码与空闲端口，不访问已有实例。Python 依赖见 `tests/backend/requirements.txt`；默认需要 `mariadb-install-db`、`mariadbd`、`mariadb`、`mariadb-dump`。设置 `MYSQL_TEST_BASE` 为官方 MySQL 8 Linux 发行目录可测试真实 MySQL 8；需保证其动态库可加载。

## 初始化与运行

1. 用管理账号在**独立新库**初始化 `database/v1/schema.sql`。数据库时区必须是 `+00:00`。不自动 DROP、TRUNCATE，不自动升级旧库。
2. 测试/演示可额外导入 `database/v1/seed.sql`（15 个虚构书目、30 个副本，无默认密码）。脚本只执行一次。
3. 给应用账号此库的 SELECT/INSERT/UPDATE/DELETE 权限；不用 root 运行应用。
4. 设置 `MYSQL_HOST`、`MYSQL_PORT`、`MYSQL_DATABASE`、`MYSQL_USER`、`MYSQL_PASSWORD`；默认主机为 127.0.0.1、端口 3306、库名 libracore_v1，用户名密码必填。
5. 管理员通过离线工具创建：在安全终端设置 `LIBRA_ADMIN_USERNAME`、`LIBRA_ADMIN_PASSWORD`、可选 `LIBRA_ADMIN_NAME` 后运行 `build/backend/libracore-admin`。用完清除这三个变量。不得把真实值写到脚本或仓库。
6. 运行 `build/backend/libracore-server`。默认只监听 127.0.0.1:8080，可通过 `LIBRA_BIND`、`LIBRA_PORT` 配置。

`GET /health` 是存活检查；`GET /ready` 验证数据库和 schema_version。凭证、端口、借阅策略格式错误会启动失败。

## 功能与规则

- 完整覆盖原 API 草案的登录、当前账号、书目/副本/读者管理、借还和记录查询；正式实现契约见 `api/backend-v1.yaml`。
- `GET /api/books` 保留旧查询地址；新 JSON 按完整草案字段，`published_on` 替代旧实验中的 `publish_year`。旧端完整联调仍需前端成员完成。
- 借期默认 30 天、有效借阅最多 5 本、登录有效期 3600 秒；分别由 `LIBRA_LOAN_DAYS`、`LIBRA_LOAN_LIMIT`、`LIBRA_SESSION_SECONDS` 配置。
- 读者只能借还自己记录；管理员代办须提供 reader_id。读者传 reader_id 被拒绝；管理员不能当作读者借书。
- 归档书目连同可借副本退藏；存在借出副本不能归档。归档后列表隐藏，按 ID 可访问历史。副本列表包含退藏副本，计数只包含未退藏副本。
- 读者禁用须先归还，禁用使全部会话失效；可重新启用，历史保留。密码、角色不能通过 Reader PATCH 修改。
- 新增、编辑和导入书目时 ISBN 必填且全库唯一，作为不透明书号（演示数据允许 DEMO 编号）；用户名、条码区分大小写且全库唯一。
- 扩展：退出登录、管理员统计、JSON 批量导入（1–100 条，全成功或全回滚）、分页导出、`overdue=true` 逾期筛选。导出响应与书目列表一致，按 meta 遍历页；导入只接受 BookCreate 字段，导出回导前去除 id/status/计数/created_at。
- 请求体最大 1 MiB；列表默认 20、最多 100；两条工作线程、等待队列 64，满则 503；登录按直接对端 IP 每分钟最多 30 次。反代后此限制共享，适合小组演示规模。

## 错误与日志

错误使用 application/problem+json；客户端按 `code` 分支，`trace_id`/`X-Request-ID` 可关联应用日志。数据库异常不会输出原始 SQL。当前固定版 Drogon 的原始框架日志整体禁用，避免驱动泄漏绑定值；应用自身记录脱敏错误码，这是安全与诊断能力的明确取舍。

若提交未确认，返回 503，但不能断言数据库没有提交。查询资源状态后再决定是否重试；系统未实现通用 Idempotency-Key。

教学过程见 `docs/learning/backend-development.md`，现场记录见 `docs/learning/development-log.md`。部署切换与旧库边界见 `deploy/backend-v1.md`。
