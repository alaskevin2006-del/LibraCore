# 完整后端服务器交付：2026-12-07

## 当前可联调入口

基础地址保持 **https://124.221.230.69:18444**，没有迁移公网域名或端口。

| 用途 | 方法与路径 |
|---|---|
| 存活 / 数据库就绪 | GET `/health` / GET `/ready` |
| 登录 | POST `/api/v1/auth/login` |
| 当前身份 | GET `/api/v1/me` |
| 图书 / 副本 | GET `/api/v1/books` / GET `/api/v1/books/{book_id}/copies` |
| 借书 | POST `/api/v1/loans` |
| 我的记录 | GET `/api/v1/me/loans` |
| 归还 | POST `/api/v1/loans/{loan_id}/return`，无请求体 |
| 退出 | POST `/api/v1/auth/logout`，无请求体 |
| 管理端 | 图书/副本/读者 CRUD、全馆借阅、`/api/v1/stats`、书目导入导出 |

登录发送 JSON `username`、`password`；其余受保护请求带 `Authorization: Bearer <access_token>`。读者借书只传字符串 `copy_id`，管理员代办再传字符串 `reader_id`。不要用 book_id 代替 copy_id。

联调管理员用户名 `admin01`，读者用户名 `R2026001`、`R2026002`。原 `R2026003` 保持停用状态。密码随机生成，仅保存在操作者本机被 Git 忽略的 `secrets/backend-accounts.local.json` 和服务器权限 600 的 `evidence/accounts.private.json`；不放到公开文档或源码。凭证由项目负责人通过私密渠道交给前端同学。

截图中的 404 已复现并解决：线上原本是 week8 查询镜像，不含登录/借阅路由。现在空登录 JSON 返回 422（字段校验），合法账号返回 200，合法借书返回 201。

## 实际部署结构

- 新版本目录：`/srv/libracore/releases/backend-20261207`。
- 实际 Docker 构建成功；复用服务器已有 Drogon 1.9.14 工具链，单线程编译，构建限制 768 MiB / 0.75 CPU。镜像 `libracore-backend:20261207`。
- 版本目录已安装 `deploy/backend-build.dockerignore` 为 `.dockerignore`，后续重建只发送后端源码及构建文件，不将私有迁移账本、账号文件和备份送入构建上下文。
- 新容器 `libracore-backend`：512 MiB / 0.75 CPU，只读根文件系统、非 root、日志轮转、就绪检查。回环端口 `127.0.0.1:18082`。
- 数据库沿用 LibraCore 专属 MySQL 容器（实际 8.0.46），新增独立库 `libracore_v1` 和独立最小权限应用账号；原库及旧 API 保留。
- 只修改 LibraCore 原有 Caddy 配置的 upstream，并验证后热重载该容器。公网仍为 18444，证书验证开启。没有重载其他站点入口。
- 原 IP 证书只读复用，现有 Libre Caddy 每 6 小时重载以读取续期证书；没有改动证书签发项目。该依赖仍需维护，不能误认为 LibraCore 独立签发了证书。
- 维护入口：`/srv/libracore/runtime/backend-compose.sh ps|logs|restart`。旧 `lkx-compose.sh` 只管理第八周服务，不用于更新完整后端。

## 数据迁移与真实性边界

迁移脚本先检查目标库不存在、数据是已核实的演示集、旧密码全部为 mock_hash，再备份和导入。任何真实密码/不同规模数据都会拒绝自动处理。

迁移了 15 个书目、43 个逻辑副本、4 个账号、2 条有效借阅。读者 ID 与借阅 ID 保持，管理员 ID 加偏移避免旧两张账号表的 ID 冲突；密码占位值替换为随机真实密码的 scrypt 编码。

旧库只有书目数量，没有真实条码，所以副本使用 `LEGACY-LOGICAL-*` 标签，明确是演示逻辑副本，**不是声称恢复了实体书条码**。旧借阅映射保存在私有迁移账本，原始 SQL 备份完整保留。

书目 3、7 各有 1 本不可借库存却没有对应借阅，不能凭空创建历史记录。这两本暂以 retired 状态隔离，保持可借数量不增加；未退藏总数相对旧计数少 2。本项目默认查询只计算未退藏副本。恢复实际流通前应核对实物，不应自动改为 available。

旧数据只存出版年份，不能据此编造具体月日，新 published_on 保持 null，旧年份与创建时间保存在迁移账本。旧借出/应还时间按旧部署 Asia/Shanghai 转为 UTC，仍可查询原有逾期记录。

公网验收另产生 1 个标记清楚的测试书目、1 个读者、1 个副本、1 条借阅；完成后书目归档、读者禁用、借阅归还，保留历史以供审查。

## 实测证据

| 验证 | 结果 |
|---|---|
| Windows 直连公网 HTTPS，不跳过证书、不使用代理 | 12 组检查通过 |
| 管理员、读者真实登录及权限 | 通过 |
| 公网 4 请求抢同一副本 | 1 次 201，3 次 409 |
| 归还、重复归还、归属、禁用撤销 | 通过 |
| 新借阅 UTC 时间与当前时间 | 差值小于 120 秒 |
| 旧书目、旧借阅 | 可查 |
| 新 API 单独重启 | 就绪恢复、会话保留 |
| 服务器实际备份与独立库恢复 | 表数量和副本/借阅不变量通过；恢复测试库随后删除 |
| 其他项目 | 19 个原有容器 ID、启动时间不变且仍运行 |
| 网络隔离 | MySQL 未发布宿主端口，API 只发布回环端口 |
| 时区修复后的本地 MySQL 8 回归 | 35 组检查通过；CTest 通过 |

证据：[公网](../../tests/backend/results-public.json)、[服务器](../../tests/backend/results-host.json)、[重启](../../tests/backend/results-host-restart.json)、[迁移](../../tests/backend/results-migration.json)。Qt GUI 本身未操作，已为前端提供可用后端，不把 HTTP 验收等同于界面验收。

## 持续维护与回滚

已安装部署用户的单条 cron：**北京时间每天 03:15** 执行项目专属备份，保存到 `/srv/libracore/runtime/backups/backend-v1`，保留约 14 天；原有其他 cron 条目未覆盖。首次备份及恢复演练已执行。备份含敏感数据，只允许维护人员读取。

旧版本容器和原库仍保留。若必须回滚，先停止本项目写操作并保存 v1 备份；恢复 `evidence/Caddyfile.before` 到原挂载配置并仅重载 `libracore-https`。这只能恢复旧版查书能力，会使登录/借还再次不可用，且不能将新写入的 v1 记录假装已同步回旧库。常规应用版本回滚应使用兼容 v1 数据模型的镜像。

新服务器脚本、构建文件和验收脚本随代码提交。GitHub Actions 文件仍受现有 OAuth `workflow` 权限限制，保留本地；不将其描述为已在 GitHub 自动运行。
