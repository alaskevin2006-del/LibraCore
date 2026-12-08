# 前后端覆盖与联调交付（2026-12-08）

## 入口与版本

联调分支 `codex/fullstack-integration`，复用 DHW `28f4e36` 读者端和 HYQ `553bdba` 管理端。现有 main 不是本次整合结果。公网地址保持 **https://124.221.230.69:18444**；客户端默认即该地址，也可通过 LIBRACORE_API_URL 切换。

本地独立工作树为原仓库的 build/fullstack-worktree，原工作区未提交内容和成员分支未覆盖。客户端构建入口 client/CMakeLists.txt。

## 覆盖功能

- 真实登录、按角色进入读者/管理员界面、退出撤销服务端会话、401 返回登录页。
- 图书搜索/分类/分页/详情；出版日期统一 published_on。
- 选择副本条码后借书、我的借阅分页/逾期筛选、确认归还。
- 收藏持久化、幂等新增、本人取消；管理员发布/编辑/撤下公告，读者查看真实公告。
- 姓名/邮箱自助更新；校验旧密码后修改密码并撤销全部会话。
- 复用现有图书、副本、读者管理；借阅响应补齐书目和读者展示字段。
- 服务端借阅统计；复用 CSV 解析、逐条导入和本地导出。

封面仍为缺图占位，没有虚构图片。续借、预约、罚金不在当前已有前端功能范围，未新增这些业务。

## 实测

- 后端 Release 构建和 CTest 通过。
- 真实 MySQL 8.0.40 隔离测试 **41 组通过**，涵盖原有事务/并发/回滚/备份恢复及新增功能和 Qt 联调。
- Qt 6.10.2 实际页面连接真实数据库：登录表单、借阅确认、收藏、资料保存、修改密码通过；管理各页可创建并读取真实数据。最终 Qt 测试 **0 失败、0 警告**，日志 tests/client/results-qt.txt。
- Qt 为 Linux 离屏测试，没有声称 Windows 桌面人工视觉验收。管理员写入的权限与持久化由 HTTP 集成测试覆盖，不把全部按钮描述成逐一人工点击。
- Windows 公网 HTTPS **15 组通过**，开启证书验证，含真实账号、并发借还、收藏、公告与改密撤销会话。证据 tests/backend/results-public-v2.json。
- 服务器镜像 libracore-backend:20261208 已构建并启用，schema 2 就绪；另外 **19 个项目容器** ID、启动时间、运行状态保持不变。证据 tests/backend/results-activation-v2.json。

## 维护

服务器版本目录 /srv/libracore/releases/backend-20261208。升级前完整数据库备份保存在该目录私有 evidence 下；仅新增表，不覆盖原账号和借阅。只重建本项目 API，数据库和 HTTPS 代理不重启。

维护入口 /srv/libracore/runtime/backend-compose.sh 已指向新版。既有每日备份覆盖整个库，包含新表。旧镜像保留；迁移是兼容旧应用的新增变更，回退应用不需要删除新表或用户数据。

公网验收使用标记清晰的临时读者、书目、副本和公告；完成后借阅归还、书目归档、读者停用、公告撤下、收藏移除，保留历史。真实用户密码未更改，凭证仍只在原本机忽略的 secrets 文件里。

## 复现

后端：cmake -S server/backend -B build/backend -DCMAKE_BUILD_TYPE=Release，然后构建并运行 CTest。tests/backend/integration.py 创建隔离数据库；MYSQL_TEST_BASE 指定 MySQL 安装目录，不能指向生产数据库。

客户端：Qt 6.10 Quick/Network，cmake -S client -B build/client 后构建。联调额外安装 QuickTest，并设置 -DLIBRA_CLIENT_TESTING=ON；把生成的 appclient 路径传入 LIBRA_QT_RUNNER，再运行隔离测试。测试账号由驱动脚本通过进程环境传入，不硬编码真实密码。

CSV 逐条导入允许部分成功，界面显示已确认数量；后端 /api/v1/books/import JSON 批量接口另提供整体事务语义。CSV 导出读取多页，不是跨分页事务快照。
