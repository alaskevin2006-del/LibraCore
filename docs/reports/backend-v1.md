# LKX / ZYJ 完整后端交付记录

日期：2026-11-20。开发起点为本机 `lkx` 分支上的既有工作区；没有重置原有未提交改动，没有提交、推送或修改现有服务器。

## 实现内容

- 认证：密码 scrypt、随机 bearer token、摘要入库、到期、退出、禁用撤销、登录限流。
- 书目/副本/读者：查询、分页、创建、编辑、归档/退藏/禁用，保留历史。
- 借还：角色与归属校验、借期与上限、事务、统一锁顺序、数据库唯一约束、有限并发失败重试。
- 扩展：统计、JSON 整批事务导入、分页导出、逾期筛选。
- 工程：独立管理员初始化工具、完整 OpenAPI、独立部署模板、CI 工作流、数据字典及备份恢复说明。
- 教学：约 31 KB 的 [真实开发过程教程](../learning/backend-development.md)，另附 [现场记录](../learning/development-log.md)。

## 实测结果

| 检查 | 结果 |
|---|---|
| GCC 15.2 / CMake 4.2.3 / Drogon 1.9.11，Debug 构建 | 通过 |
| 从 `server` 默认入口 Release 构建 | 通过，构建日志无 warning/error |
| CTest 验证、密码与 token 单元测试 | 1/1 测试程序通过，含多项断言 |
| MySQL 8.0.40，最终 Release 产物 | 35 组集成检查通过 |
| MariaDB 11.8.6，最终 Release 产物 | 35 组集成检查通过 |
| OpenAPI | 29 个操作全部执行，真实响应通过 schema 校验 |
| 同副本 8 请求并发 | 一次 201，七次 409 |
| 同读者并发借不同书目 | 借阅上限保持有效 |
| 同记录并发归还 | 一次 200，一次 409 |
| 插入借阅中途故障、批量导入后项失败 | 回滚，数据库不变量保持 |
| 应用重启、数据库断开与重启 | 会话/数据持久化、503/健康检查、重连通过 |
| 备份恢复 | 实际 dump 到独立新库恢复，表数量与不变量校验通过 |
| 原第八周构建目标 | `LIBRA_BUILD_WEEK8=ON` 构建通过 |
| 客户端保护 | 运行前后文件哈希对比：变更 0 |

详细证据：[MySQL](../../tests/backend/results-mysql8.json)、[MariaDB](../../tests/backend/results-mariadb.json)。35 是测试组数，非 HTTP 请求总数。数据库测试均在本机独立临时实例运行。

## 复现

参照 [后端运行说明](../../server/backend/README.md) 安装依赖后：

```bash
cmake -S server/backend -B build/backend -DCMAKE_BUILD_TYPE=Release
cmake --build build/backend -j2
ctest --test-dir build/backend --output-on-failure
python3 tests/backend/integration.py build/backend
# 真实 MySQL 8：另设 MYSQL_TEST_BASE 为已安装发行目录，再运行同一测试脚本。
```

本次没有运行 Docker Engine；Compose、CI YAML 做了静态解析和隔离配置检查，不等于镜像和远程 CI 已运行。CI 工作流提供后续提交时的构建及 MariaDB 验证，不替代本次真实 MySQL 测试。

## 交付边界

现有服务器、公网入口和其他项目均未改动。新版本没有上线，Qt GUI 联调未执行。旧数据库的借阅缺少副本映射，不能自动迁入新模型；具体切换、核对、备份和回滚顺序已写入 [部署说明](../../deploy/backend-v1.md)。

本次覆盖 LKX/ZYJ 的后端实现与本地验收，不把前端页面、团队 Review/PR、旧库人工映射或正式公网部署列为已经完成。
