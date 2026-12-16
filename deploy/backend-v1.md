# 完整后端部署与数据维护

**现有服务器已于 2026-12-07 上线完整后端**，公网地址保持不变。实际采用 `compose.backend-host.yaml` 及已有数据库/HTTPS入口，见 [服务器交付报告](../docs/reports/backend-deployment-20261207.md)。下文独立 Compose 为新环境模板，不能直接在已有18081端口的服务器盲目执行。

## 部署隔离

新配置为 `compose.backend.yaml`，项目名 `libracore_backend_v1`、独立数据卷及网络、宿主回环端口默认 18081。它不复用第八周数据库卷，不启动或修改共用 Caddy，不占用公网 80/443。数据库不发布宿主端口。

在独立检出目录准备被忽略的 `deploy/.env`，仅包含运行时 `MYSQL_ROOT_PASSWORD`、`MYSQL_PASSWORD` 等真实配置。不要把密码作为命令行参数或提交到 Git。由管理人员安全输入环境变量，禁止 `set -x`。

```bash
docker compose -f deploy/compose.backend.yaml config --quiet
docker compose -f deploy/compose.backend.yaml up -d --build
curl --fail http://127.0.0.1:18081/health
curl --fail http://127.0.0.1:18081/ready
```

生产初始化只运行 schema，不自动灌入演示数据。初次管理员创建：在终端安全设置三个 LIBRA_ADMIN_* 变量后，用 `docker compose -f deploy/compose.backend.yaml run --rm --entrypoint /usr/local/bin/libracore-admin -e LIBRA_ADMIN_USERNAME -e LIBRA_ADMIN_PASSWORD -e LIBRA_ADMIN_NAME server`。运行后清除终端变量。

MySQL 镜像初始化账号默认拥有本项目库的全部权限，建议初始化后将运行账号收敛到 SELECT/INSERT/UPDATE/DELETE。不要使用该运行账号做建表或触发器变更。

公网切换应在新实例本地验收后，修改**LibraCore 专属**反向代理目标至 127.0.0.1:18081，并验证 HTTPS 证书、登录及借还。已有服务器的其他站点和入口不能停止或覆盖。切换前后分别验证其他项目原有健康地址。

本次任务没有登录或修改现有服务器。Docker 配置的静态校验、实际镜像构建、公网 HTTPS 和 Qt 联调分别记录实测状态，不能从本地 HTTP 测试推断全部部署完成。

## 旧模型升级边界

旧 ZYJ 模型的 borrow_records 只有 book_id，没有 copy_id；有些库存是手工计数。不能根据书名猜出某条历史借阅对应哪本实体书。新 schema 故意在已存在同名表时失败，不使用 IF NOT EXISTS 掩盖结构差异。

切换顺序：备份旧库→创建独立 v1 库→导入经核对的书目→录入副本及真实条码→核对每条未归还记录与副本映射→通过应用规则或审核后的专用迁移导入→比对记录数量与库存→切换 LibraCore 单独入口。未建立映射前保留旧库只读查询，不能宣称历史数据已经迁移。

## 备份与恢复

仅备份本项目库。示例在容器内通过环境传密码，导出写入当前操作者控制的文件；备份含密码哈希及会话摘要，须限制文件访问并设置保留周期。

```bash
umask 077
docker compose -f deploy/compose.backend.yaml exec -T mysql sh -c \
  'MYSQL_PWD="$MYSQL_PASSWORD" exec mysqldump -u libra_backend --single-transaction --no-tablespaces libracore_v1' \
  > libracore-v1-backup.sql
```

恢复先在另一个独立空库演练，使用具备 DDL 权限的维护账号导入 dump，核对 schema_version、书目/副本/读者/借阅数量以及下面的不变量；不要直接覆盖运行中的原库。测试脚本会在临时库中实际做 dump/restore 验证（如测试结果列明）。

```sql
SELECT COUNT(*) AS inconsistent_copies
FROM book_copies c
WHERE (c.status='borrowed') <>
      EXISTS(SELECT 1 FROM borrow_records l WHERE l.copy_id=c.id AND l.status='active');
```

预期为 0。再运行核心接口测试，才能将备份标记为可恢复。备份文件存在不等于恢复成功。

## 回滚

保留上一版镜像和数据库备份。仅回退本项目应用镜像及 LibraCore 的代理目标，绝不运行全机容器清理。新旧数据模型不同，不能直接让旧程序连接 v1 库；有新借阅发生后回退旧库会丢失这些业务变化，应先停本项目写入并做数据核对。停止新项目使用带完整 `-f deploy/compose.backend.yaml` 的 compose stop；不附加 `down -v`。
