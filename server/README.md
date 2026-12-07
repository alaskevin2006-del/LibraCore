# 后端入口

**完整后端 v1 已新增**：登录鉴权、图书/副本/读者管理、事务借还、统计与批量数据操作。运行与测试见 [完整后端说明](backend/README.md)，教学文档见 [后端开发教程](../docs/learning/backend-development.md)。`cmake -S server` 默认构建完整版本；下文保留第八周历史查询目标说明。

## 第八周后端（LKX，历史目标）

只实现 `GET /health`、`GET /api/v1/books` 及 `/api/books` 兼容地址。
当前契约见 [week8-openapi.yaml](../api/week8-openapi.yaml)；原 `api/openapi.yaml` 仍为后续完整业务草案。

## 构建

Linux/WSL，C++17、CMake、Drogon 1.9.11（启用 MySQL），以及 JsonCpp、UUID、OpenSSL、zlib、MySQL/MariaDB 客户端开发库。
安装 Drogon 的构建过程也可参照 `deploy/Dockerfile.server`。已经在 WSL Ubuntu + GCC 15.2 上编译并运行。

```bash
python3 deploy/prepare_zyj.py
cmake -S server -B build/server -DCMAKE_BUILD_TYPE=Release -DLIBRA_BUILD_WEEK8=ON
cmake --build build/server -j2
```

依赖脚本读取固定提交 `63d8e78d1f63ba396ac0644b1c8c7ef0a12fad1c`，将 ZYJ 的原始 SQL 和 BookRepository 原样写入被忽略的 `build/dependencies/zyj/`，同时记录 SHA-256。
不切换分支、不合并、不改 `database/` 或他人的源码。也可通过 `-DZYJ_REPOSITORY_DIR=/path/to/repositories` 使用完整的原始 Repository。

## 启动

将 ZYJ SQL 仅导入独立测试实例；`seed.sql` 含 TRUNCATE，不能对已有业务库重新执行。
在终端设置以下环境变量（密码自行在本机安全输入，不入库）：

| 变量 | 默认值/要求 |
| --- | --- |
| MYSQL_USER、MYSQL_PASSWORD | 必填；建议只授予 libracore 的 SELECT 权限 |
| MYSQL_DATABASE | libracore（与 ZYJ SQL 相同） |
| MYSQL_HOST、MYSQL_PORT | 127.0.0.1、3306 |
| LIBRA_BIND、LIBRA_PORT | 127.0.0.1、8080 |

```bash
./build/server/server
curl --fail http://127.0.0.1:8080/health
curl --fail --get --data-urlencode 'q=软件工程' http://127.0.0.1:8080/api/v1/books
```

配置由程序在内存中构造，不自动加载 JSON、不展开 JSON 内的环境变量占位符。`config/config.example.json` 仅作结构参考。
健康检查只表示服务进程存活。数据库故障时图书查询返回 503，恢复后客户端重新查询。
日志用 `trace_id` 关联错误，不输出 Repository 错误字符串、查询词和密码。
不提供静态文件服务，不实现登录、增删改、借还；不向客户端伪造数据库缺失字段。

## 自动验收

```bash
python3 tests/lkx/integration.py build/server/server
```

需要 `mariadb-install-db`、`mariadbd`、`mariadb` 和 Python 3。
测试启动临时独立数据库，以只读账号运行 API，验证 ZYJ 种子数据、中文/作者/ISBN 查询、分页、注入字符串、参数校验、断库 503、重启持久化与重连。
报告输出到 `tests/lkx/results.json`。MariaDB 是本地 MySQL 协议验证，不能替代部署环境 MySQL 8、公网 HTTPS 与 Qt 的最终验收。
