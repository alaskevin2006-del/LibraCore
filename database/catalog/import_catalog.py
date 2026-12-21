"""Verify an offline catalog and import new ISBNs with their loanable copies."""
import argparse
import csv
import datetime
import getpass
import hashlib
import io
import os
from pathlib import Path
import re
import tempfile
import urllib.request

from PIL import Image
import pymysql

ROOT = Path(__file__).resolve().parent
MAX_BYTES = 950_000


def isbn13(value):
    s = re.sub(r"[\s-]", "", value or "").upper()
    if re.fullmatch(r"[0-9]{9}[0-9X]", s):
        if sum((10-i)*int(c.replace("X", "10")) for i, c in enumerate(s)) % 11:
            return None
        s = "978" + s[:9]
        s += str(-sum(int(c)*(1 + 2*(i % 2)) for i, c in enumerate(s)) % 10)
    if re.fullmatch(r"97[89][0-9]{10}", s):
        if sum(int(c)*(1 + 2*(i % 2)) for i, c in enumerate(s)) % 10 == 0:
            return s
    return None


def check_cover(row, data):
    if len(data) > MAX_BYTES or hashlib.sha256(data).hexdigest() != row["sha256"]:
        raise ValueError(f"{row['isbn']} 封面大小或 SHA-256 不符")
    with Image.open(io.BytesIO(data), formats=["JPEG"]) as image:
        if image.width < 80 or image.height < 130 or image.width * image.height > 16_000_000:
            raise ValueError(f"{row['isbn']} 封面尺寸不符合要求")
        image.load()


def put_file(path, data):
    """Publish a complete file without replacing an existing cover."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        pending = Path(tmp.name)
    try:
        pending.write_bytes(data)
        pending.chmod(0o644)
        try:
            os.link(pending, path)
        except FileExistsError:
            if path.read_bytes() != data:
                raise ValueError(f"封面文件冲突 {path}")
    finally:
        pending.unlink()


def read_catalog(manifest, cache, download=False):
    records = {}
    with manifest.open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream):
            key = row["isbn"]
            if not key or isbn13(key) != key or key in records:
                raise ValueError(f"ISBN-13 无效或重复 {key}")
            for name, length in (("title", 255), ("author", 255), ("publisher", 255),
                                 ("category", 100), ("description", 2000)):
                if len(row[name]) > length or (name in ("title", "author") and not row[name].strip()):
                    raise ValueError(f"{key} 字段错误 {name}")
            if row["published_on"]:
                datetime.date.fromisoformat(row["published_on"])
            path = cache / (key + ".jpg")
            if not path.exists() and download:
                url = row["image_url"]
                if not re.fullmatch(
                    r"https://(?:images\.gr-assets\.com/books|img[0-9]+\.doubanio\.com/view/subject"
                    r"|cdn\.weread\.qq\.com/weread/cover)/[a-zA-Z0-9_/-]+\.jpg", url
                ):
                    raise ValueError(f"{key} 不支持的图片来源")
                with urllib.request.urlopen(url, timeout=20) as response:
                    data = response.read(MAX_BYTES + 1)
                check_cover(row, data)
                put_file(path, data)
            data = path.read_bytes()
            check_cover(row, data)
            records[key] = (row, data)
    if not records:
        raise ValueError("书目为空")
    return records


def import_books(db, records, public_url, cover_dir, copies):
    if not re.fullmatch(r"https://[A-Za-z0-9.-]+(:[0-9]{1,5})?", public_url) or len(public_url) > 1990:
        raise ValueError("请使用客户端可访问的 HTTPS 服务根地址")
    with db.cursor() as cur:
        cur.execute("SELECT TABLE_NAME, ENGINE FROM information_schema.tables "
                    "WHERE table_schema=DATABASE() AND table_name IN ('books','book_copies')")
        if dict(cur.fetchall()) != {"books": "InnoDB", "book_copies": "InnoDB"}:
            raise ValueError("需要 InnoDB 的 books 和 book_copies 表")
        cur.execute("SELECT isbn, cover_url FROM books LIMIT 0")
        cur.execute("SELECT isbn FROM books WHERE isbn IS NOT NULL")
        existing = {isbn13(isbn) for isbn, in cur}
        added = 0
        for key, (row, data) in records.items():
            if key in existing:
                continue
            name = row["sha256"][:32] + ".jpg"
            put_file(cover_dir / name, data)
            cur.execute("INSERT INTO books (isbn,title,author,publisher,category,published_on,"
                        "description,cover_url) VALUES (%s,%s,%s,%s,%s,%s,%s,%s)",
                        (key, row["title"], row["author"], row["publisher"] or None,
                         row["category"] or None, row["published_on"] or None,
                         row["description"] or None, public_url + "/media/covers/" + name))
            book_id = cur.lastrowid
            cur.executemany("INSERT INTO book_copies(book_id,barcode,status) VALUES (%s,%s,'available')",
                            [(book_id, f"LC-{key}-{i:02}") for i in range(1, copies + 1)])
            added += 1
    return added


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--csv", type=Path, default=ROOT / "books_zh.csv")
    parser.add_argument("--cache", type=Path, default=ROOT / "covers")
    parser.add_argument("--download", action="store_true", help="下载缺失的 JPEG 并校验摘要")
    parser.add_argument("--apply", action="store_true", help="写入指定数据库和封面目录")
    parser.add_argument("--database")
    parser.add_argument("--user", default=os.getenv("DB_USER"))
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=3306)
    parser.add_argument("--public-url", default=os.getenv("LIBRA_PUBLIC_URL"))
    parser.add_argument("--cover-dir", type=Path, default=os.getenv("LIBRA_COVER_DIR"))
    parser.add_argument("--copies", type=int, default=2)
    args = parser.parse_args()
    if args.apply and not (args.database and args.user and args.public_url and args.cover_dir
                           and 1 <= args.copies <= 99):
        parser.error("写入需要数据库、用户名、HTTPS 根地址、封面目录及 1–99 册副本")
    records = read_catalog(args.csv, args.cache, args.download)
    print(f"已校验 {len(records)} 条书目及 JPEG 封面")
    if not args.apply:
        return
    password = os.environ["DB_PASSWORD"] if "DB_PASSWORD" in os.environ else getpass.getpass()
    with pymysql.connect(host=args.host, port=args.port, user=args.user, password=password,
                         database=args.database, charset="utf8mb4", autocommit=False) as db:
        try:
            added = import_books(db, records, args.public_url.rstrip("/"), args.cover_dir, args.copies)
            db.commit()
        except Exception:
            db.rollback()
            raise
    print(f"新增书目 {added}，新增副本 {added * args.copies}，跳过已有 ISBN {len(records)-added}")


if __name__ == "__main__":
    main()
