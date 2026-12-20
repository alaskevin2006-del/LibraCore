# 后端开发现场记录

## 2026-12-08：按实际前端补齐并联调（进行中）

- 从 backend-v1 新建独立 worktree/分支 codex/fullstack-integration；读者端复用 DHW 28f4e36，管理员端复用 HYQ 553bdba。原工作区未提交改动和成员分支均保留。
- 对照源代码发现：借阅按钮只支持模拟、收藏仅驻留内存、公告是静态数组、改密是空页面，管理端尚无登录入口。不能以服务器接口测试代替界面联调。
- 新增可独立应用的 002 迁移：favorites 以 user_id/book_id 联合主键防重复，announcements 保留发布者并软撤下。没有改写原有借阅数据。
- 改密要求当前密码，事务内更新 scrypt 哈希并撤销全部会话；登录按同一用户行加锁，避免旧密码登录与改密并发时生成新会话。
- 借阅响应通过 JOIN 返回 book_id/title/barcode/reader_name，保留原有单表加锁顺序；前端出版日期统一为 published_on。
- 已实际构建新增后端和 Qt 6.10.2 客户端，CTest 通过，真实 MySQL 8 测试 40 组通过；Qt 仅启动尚不等于联调完成，正在增加真实页面与数据库共同运行的验收。
- 构建提示 Qt folderlistmodel 插件依赖缺失，待补安装并验证 CSV 文件对话框；此项没有掩盖为通过。


## 2026-12-07：从本地完成到真实上线

- 公网 `/health` 200，`POST /api/v1/auth/login` 404；Docker 镜像仍为 week8 查询版，定位为未上线新路由，不是域名迁移。
- 通过已有 SSH 密钥连接已核对的主机，只管理 `/srv/libracore`；没有使用其他项目的密码或改动其配置。
- 旧库实查：15 个书目、3 个读者、1 个管理员、2 条借阅，所有密码都是 mock_hash。两处库存差额没有借阅依据。
- 先私有备份旧库，再建独立 v1 库；迁移 43 个逻辑副本，明确标记非实体条码；2 个库存不明副本隔离，未伪造借阅。账号用随机密码替换占位值，凭证只保留私有文件。
- 发现线上数据库默认时区来自 Asia/Shanghai；此前新代码假定数据库 UTC。改在每次事务的同一连接执行 `SET time_zone='+00:00'`，不修改全局时区。修复后 CTest 与 MySQL 35 组回归通过。
- 使用服务器已缓存 Drogon 1.9.14 镜像构建，限制 CPU/内存并单线程编译；实际启动独立 API 容器，私有端口18082。先内部登录检查，再只切换 LibraCore Caddy upstream，公网18444保持。
- Windows 公网 HTTPS 12 组验收通过，包括真实账号登录、4请求并发借还、权限、UTC时间。API单独重启后会话保留。
- 服务器真实备份恢复演练通过；新增每日北京时间03:15项目备份。19个其他项目容器ID/启动时间保持不变，原库未改动。
- 详细现状与核对项见 `docs/reports/backend-deployment-20261207.md`。11月20日未部署的记录保留为历史状态，不再代表当前线上状态。

## 2026-11-20：检查与初始设计

- 工作分支为 `lkx`，开始时已有未提交的第八周后端及部署文件。保留这些内容，不重置、不覆盖客户端。
- 阅读 README、周计划、完整 API 草案、现有 Controller/Adapter、固定提交 ZYJ Repository 与 SQL。
- 当前数据库目录仅有占位 SQL；实际查询依赖 `build/dependencies/zyj`。旧模型无 book_copies，借阅关联 book_id，不能兑现完整接口的副本借还语义。
- 决策：保留第八周目标，新增独立 `server/backend` 完整后端目标与 `database/v1` 脚本。复用 Drogon、环境配置方式、参数化查询、错误结构和分页约定；不把旧数据库原地改成新模型。
- 初始方案：C++17；Controller → Service → Repository；有界工作线程执行同步数据库事务，HTTP 事件循环不等待 SQL/密码计算；提交回调确认后才返回成功。
- 认证采用随机 opaque token，数据库只保存 token 摘要；密码用 OpenSSL scrypt。统一 users 表，读者 ID 等于登录 ID。
- 借期先实现可配置 30 天、最多 5 本；不增加续借/罚金。采用统一书目→读者→副本→借阅锁顺序，库存由副本聚合，不维护容易漂移的冗余计数。
- 纳入统计、JSON 批量导入导出、逾期查询；保留 CSV 作为调用端转换选项。新增功能单独记录扩展契约，不修改客户端。
- 验证环境：本机 WSL 已有 Drogon、CMake、MariaDB；尚未发现 Docker。MariaDB 测试不能冒充 MySQL 8 验收。

## 首次构建与环境修正

- 首次 C++ 构建成功，但出现 `-Wdangling-reference`（分页参数临时 initializer_list）和 `-Wmisleading-indentation`（压缩书写的循环后 return）。将分页参数改成具名数组，随后统一格式化新增代码，避免可读性问题。
- 构建后的 `/tmp` 文件在下一次 WSL 启动后消失。`uptime` 显示 WSL 刚启动，`/tmp` 为 tmpfs。改用 WSL 持久目录 `/root/libracore-work/build` 存放产物；测试数据库仍在单次测试进程内使用临时目录。
- 诊断命令 `tail -70` 被本机 uutils 拒绝，改成标准形式 `tail -n 70`。这属于环境问题，不是 C++ 编译失败。
- 开始独立 MariaDB HTTP 集成测试；同时下载官方 MySQL 8.0.40 历史二进制，以验证真实 MySQL 引擎，而非把协议兼容视为相同实现。该版本用于兼容性实验，不作为生产版本推荐。

## 第一轮集成失败与修复

- 单元测试通过；真实 HTTP 测试运行至重复用户名时失败：`POST /api/v1/readers: expected 409, got 503; code=SERVICE_UNAVAILABLE`。
- 核对固定版本 `MysqlConnection.cc::outputError()`：MySQL 驱动抛出通用 SqlError，未提供 errno/SQLSTATE，也未转换成 UniqueViolation。新增兼容映射：优先 errno=1062，旧版只检查固定 `Duplicate entry ` 前缀；绝不向客户端输出异常原文。
- 同一源码检查发现框架在 SQL 失败时输出拼接后的 SQL。仅在应用 catch 中脱敏还不够。新增 Logging.h 屏蔽框架原始日志，应用独立记录 request/code。测试会检查凭证、token 和哈希未进入日志。
- 代码审查发现书目锁之后再做普通 SELECT 可能读到 REPEATABLE READ 的旧快照；改为直接通过 `SELECT ... FOR UPDATE` 返回当前书目状态。这是审查发现，不是声称测试已复现。
- MySQL 二进制在当前 Ubuntu 缺 `libaio.so.1`，系统提供 `libaio.so.1t64`；只在测试工具私有目录创建兼容链接，使用局部 LD_LIBRARY_PATH，不改系统库链接。

## 并发差异：假设、证据与第二次修复

- MySQL 8.0.40 首轮 33 组检查通过；MariaDB 11.8.6 并发借同一副本出现 `201×1、409×6、503×1`，未产生重复借阅，但返回语义不够稳定。
- 最初怀疑聚合查询参与加锁，拆成单表当前读；复测仍出现同样 503，因此这次拆分不能算该失败的完整修复。
- MariaDB 日志出现 `Got error 123 when reading table ... book_copies`。增加仅输出固定分类的诊断，确认匹配 `Record has changed since last read`，记录 `DB_ROW_CHANGED_RETRY`，不打印 SQL 或用户数据。
- 将事务执行抽成 `transact()`，对提交前明确失败的行变化/死锁/锁等待错误先回滚，再有限重试整个事务，最多额外两次。不重试提交结果不确定的请求。
- 修复后 MariaDB 33 组检查通过，8 个请求为 1 次 201、7 次 409；相同读者抢不同书目仍受借阅上限约束。
- 后续增加实际 OpenAPI 响应校验与 29 个路由覆盖检查，并将 MySQL/MariaDB 日志隔离到不同目录，避免互相覆盖。

## 最终验证与交付

- 从 `server` 默认入口重新进行 Release 构建，CTest 通过；Release 构建日志无 warning/error。原第八周目标也重新构建成功。
- 最终 Release 产物分别在 MySQL 8.0.40 和 MariaDB 11.8.6 通过 35 组检查，涵盖 29 个操作、响应 schema、扩展接口权限、退藏后拒借、回滚、并发、重启及真实备份恢复。
- 输出 `api/backend-v1.yaml`、运行/部署说明、数据字典、CI 工作流、详细教学文档与交付报告。CI 未推送运行；Docker 未实际构建运行，不标为通过。
- 检查客户端初始哈希清单：变更 0。未连接或修改现有服务器。保留原有未提交文件，不提交或推送仓库。

### Qt 真联调首次失败与修复

- 首次 Qt 登录返回 HTTP 状态 0，而同环境 Python HTTP 登录正常。定位到 `Q_INVOKABLE request` 接收的 QVariant 实际包含 QJSValue，直接 QJsonDocument::fromVariant 无法得到 JSON，客户端提前拒绝请求。显式 QJSValue::toVariant 后，Qt 登录和真实借阅按钮通过。
- Qt 流程通过后，仍发现 ListModel 接收 null 时产生角色告警、首页高度绑定循环。前者仅在展示模型中将可空字段归一为空串；后者去掉滚动区高度与内容高度互相依赖。随后把所有 Qt 警告设为测试失败继续复查。
- 服务器 20261208 镜像已实际构建；此时仍未切换线上，等待界面无警告测试。

### 本轮完成验证

- Qt 零警告真实流程通过；资料保存鼠标测试先受离屏窗口尺寸影响，调整测试窗口后通过。改密后外层测试旧 token 合理失效，驱动改为重新登录。
- 最终 MySQL 41 组通过，包含 Qt；线上 002 迁移与 20261208 镜像已启用，公网 HTTPS 15 组通过。其他 19 个项目容器未变。
- 教学文档第 15 章记录实际设计和上述调试过程；结果与运行方式见 fullstack-integration-20261208 报告。
