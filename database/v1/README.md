> 封面补全版本升级至 schema_version=3：新库依次执行 schema.sql、002_reader_services.sql、003_book_covers.sql；已有 v2 库备份后只执行 003 一次。迁移仅新增可空 cover_url，不重置数据。

> 2026-12-08：当前应用要求 schema_version=2。新库依次执行 schema.sql、migrations/002_reader_services.sql，再按需执行 seed.sql。已有 v1 库先备份，仅执行 002 迁移；不重复运行 schema.sql。

# v1 数据模型与初始化

此目录由本次 LKX/ZYJ 完整后端工作新增。原 `database/schema.sql`、`seed.sql` 和固定提交依赖不覆盖。

`schema.sql` 仅在已选定的独立新库执行；不创建/切换数据库，不删除旧表。不使用 IF NOT EXISTS 掩盖同名旧结构。`seed.sql` 是一次性虚构样例，不用于重置业务数据；用户由维护工具或管理员 API 创建。

| 表 | 主键、关系与主要约束 |
|---|---|
| users | BIGINT id；username 大小写敏感且唯一；role reader/admin；is_active；密码仅存 scrypt 编码 |
| books | BIGINT id；非空 ISBN 唯一；status active/archived；元数据与副本分离 |
| book_copies | book_id → books；barcode 大小写敏感且全局唯一；available/borrowed/retired |
| borrow_records | reader_id → users，copy_id → book_copies；外键 RESTRICT；active/returned；生成列唯一约束防止同一副本重复有效借阅 |
| sessions | token SHA-256 摘要主键；user_id → users；UTC 到期时间；用户删除级联仅删除会话 |
| schema_version | 当前版本 3（依次保留版本记录），就绪检查用 |

所有业务时间使用 UTC。users/books/copies 的 created_at 默认数据库当前时间，因此数据库默认时区必须配置 +00:00。应用返回 RFC3339 UTC，published_on 仅为日期。

索引按实际查询添加：书目状态/分类、副本书目/状态、借阅读者/状态、借阅状态/应还时间、会话有效期。LIKE 含前导百分号不保证使用普通索引；大规模全文搜索应另行评估。

库存由副本聚合；总数排除 retired，可借数仅 available。历史对象软删除，保持外键关系。逾期实时推导，不是独立生命周期状态。

工程解释与 ER 图见 [开发教程](../../docs/learning/backend-development.md)。备份恢复和旧模型迁移边界见 [部署说明](../../deploy/backend-v1.md)。
