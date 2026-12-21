# 书栖 · 带封面批量入库

默认清单 `books_zh.csv` 收录 400 种中文书，小说、文学、计算机、历史各 100 种。每种默认 2 册，条码形如 `LC-9787530221532-01`。数量为课程演示配置。旧清单 `books.csv` 另含 18 种中文书与 282 种英文书，仅在显式指定 `--csv books.csv` 时导入。

## 共享环境

这批中文书已通过管理员接口导入项目共享环境，无需再次执行。导入前后在架书目由 27 种增至 427 种，原有条目及库存未变。对新增记录核对了 400 个封面文件的 SHA-256、800 个条码及书目关联。使用支持封面字段的客户端进入“图书大厅”，可搜索《活着》或 ISBN `9787530221532`。Git 提交不触发服务器发布。

下方命令仅用于其他独立部署。MySQL 导入需要书目表已包含 `cover_url`，并且服务器能提供图片。早期版本的后端没有封面服务，单独更新客户端或初始化旧版 schema 无法让独立环境显示封面。

## 先核对环境

- 在数据库和封面目录均已备份的环境中操作。不要重跑旧版 `seed.sql`，它会清空旧记录。
- 原始 `zyj` 库先执行 `SHOW COLUMNS FROM books LIKE 'cover_url';`。仅当没有该列且使用旧版无 `schema_version` 的库时，在目标库执行一次 `zyj_cover.sql`。DDL 独立于导入事务。
- 使用团队新版时，按团队含封面功能的后端版本（如 `dhw@c1ec96e`）的 `database/v1` 说明升级到版本 3。已执行 003 的库不用再加列。旧版客户端本身没有封面展示功能。
- 这是在服务器侧执行的 MySQL 离线导入。设置实际的 `LIBRA_PUBLIC_URL` 和 `LIBRA_COVER_DIR`，导入进程须能写入后端使用的同一持久卷，服务需要能读取图片。客户端使用 HTTPS，反向代理须转发 `/media/covers/`。脚本不会连接线上 API 或自动执行迁移。

## 执行

在本目录用 Python 3.11 运行。优先使用离线包内的 `covers/`，或将该目录放在 CSV 旁。Git 仅记录来源、文件摘要及书目，未收录第三方封面二进制文件。没有缓存时可使用 `--download` 从清单下载。外站可能拒绝访问或更新图片，若校验失败请使用已核验的离线包。

```sh
python -m pip install -r requirements.txt
python import_catalog.py --download
python import_catalog.py
```

默认只检查书目和封面，不连接数据库。下方参数为示例，请换为实际数据库、账号、外部根地址和封面目录。省略密码时交互输入，也可从 `DB_PASSWORD` 读取。

```sh
python import_catalog.py --apply --database libra_core --user catalog_importer --public-url https://library.example.org --cover-dir /srv/libra/media/covers --copies 2
```

仅需读取书目及写入书目、副本的权限。使用本机 MySQL 或安全隧道。已有 ISBN（含带分隔符、有效 ISBN-10 和归档书目）整条跳过，不覆盖原图、不补副本。批内重复 ISBN、无效校验位及缺图会阻止写入。任一 SQL 失败会回滚整批书目和副本。文件系统独立于事务，失败后可能留有未引用图片，重试会按内容复用。封面目录须支持硬链接。不要并行运行多个导入任务。

## 数据与署名

- 新中文清单来自微信读书的[小说](https://weread.qq.com/web/category/100000)、[历史](https://weread.qq.com/web/category/200000)、[文学](https://weread.qq.com/web/category/300000)、[计算机](https://weread.qq.com/web/category/700000)公开书目和详情页。`source` 可逐条回查。入选时检查 ISBN-13、标题、作者、出版社、日期与 JPEG，并排除既有 ISBN 与同名书。分类按四组整理，日期取自平台，可能与纸质版印刷日期不同。套装只建一条书目，例如《红楼梦》使用套装书号并注明分册。未收录图书正文。
- 旧清单中文书目选自 [Sijar-1/bookInfoSpider](https://github.com/Sijar-1/bookInfoSpider/blob/4004a64656b425940b1c88a32aed5740d89f12ac/share_bookdb.sql) 的书目字段，封面来自每条记录列明的豆瓣图片地址。仅解析数据，未执行第三方 SQL。人工整理分类和译者。11 条日期仅到月，保留在说明中，日期列留空。
- 英文书目来自 Zygmunt Zając 的 [goodbooks-10k](https://github.com/zygmuntz/goodbooks-10k/tree/6dd165b555a7b47b2dd36743a425776e641ff50c)，使用 books.csv 和 books_xml 的版本信息。按 XML 核对 ISBN、出版社、日期与图片链接，抽取作者与页数，将热门书架标签映射为中文类别。英文数据改编部分按 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 共享。分类仅供筛选。
- `source` 为数据来源，英文条目斜线后为 Goodreads ID。`image_url` 为原始下载地址，`sha256` 为 JPEG 的完整摘要。图片版权归各权利人，书目数据许可不代表图片授权。离线封面供本地课程预览，公开发布前另行核对授权。

## 本地验证

中文批次在两套已有 300 种旧清单图书的本地测试库上各新增 400 种、800 册，重复执行新增 0 条。重启后再次核对新版测试库中的 400 项封面与副本。

以下为旧清单测试。在 MySQL 8.4.7 的两个隔离库运行。旧版基于 `zyj@c6e0eb2` 和补列脚本，新版基于 `dhw@c1ec96e` 的 v1 schema、002、003 和 seed。

| 检查 | 结果 |
| --- | --- |
| 旧版书目 / 副本 | 16 / 44 → 316 / 644，原有 3 条借阅记录保留 |
| 新版书目 / 副本 | 15 / 30 → 315 / 630 |
| 两库重复导入 | 各跳过 300，新增 0 |
| 最后一条副本条码冲突 | 整批回滚，冲突测试库仍为 15 种 / 31 册 |
| 重启后 | 两库各 300 条路径与 JPEG 摘要匹配，每种有 2 册可借 |
| 旧版存储过程 | 停用读者被拒绝，正常读者借还《三体》后可借数 2 → 1 → 2 |

新中文清单可用下面的只读查询核对《活着》，再从客户端检查图片和库存。

```sql
SELECT b.isbn, b.title, b.cover_url, c.barcode, c.status
FROM books b JOIN book_copies c ON c.book_id = b.id
WHERE b.isbn = '9787530221532';
```
