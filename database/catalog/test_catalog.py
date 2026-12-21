"""Run with python -m unittest in this directory. No DB or network needed."""
import csv
from collections import Counter
import hashlib
import io
from pathlib import Path
import tempfile
import unittest

from PIL import Image

from import_catalog import ROOT, check_cover, isbn13, put_file


class CatalogTests(unittest.TestCase):
    def test_isbn(self):
        self.assertEqual(isbn13("0-439-02348-3"), "9780439023481")
        self.assertEqual(isbn13("978-7-5366-9293-0"), "9787536692930")
        for value in (None, "DEMO-001", "0-439-02348-4", "9787536692931"):
            self.assertIsNone(isbn13(value))

    def test_manifest(self):
        with (ROOT / "books.csv").open(encoding="utf-8-sig", newline="") as stream:
            rows = list(csv.DictReader(stream))
        self.assertEqual(len(rows), 300)
        with (ROOT / "books_zh.csv").open(encoding="utf-8-sig", newline="") as stream:
            chinese = list(csv.DictReader(stream))
        self.assertEqual(Counter(row["category"] for row in chinese),
                         {"文学": 100, "小说": 100, "计算机": 100, "历史": 100})
        for row in chinese:
            self.assertRegex(row["source"], r"^https://weread\.qq\.com/web/bookDetail/[a-z0-9]+$")
            self.assertRegex(row["image_url"], r"^https://cdn\.weread\.qq\.com/weread/cover/[a-zA-Z0-9_/-]+\.jpg$")
        rows.extend(chinese)
        for key in ("isbn", "sha256", "title"):
            self.assertEqual(len({row[key] for row in rows}), len(rows))
        for row in rows:
            self.assertEqual(isbn13(row["isbn"]), row["isbn"])
            self.assertRegex(row["sha256"], r"^[0-9a-f]{64}$")
            self.assertTrue(row["author"] and row["publisher"] and row["category"])

    def test_cache_integrity(self):
        buf = io.BytesIO()
        Image.new("RGB", (100, 150)).save(buf, "JPEG")
        data = buf.getvalue()
        row = dict(isbn="9787536692930", sha256=hashlib.sha256(data).hexdigest())
        check_cover(row, data)
        with self.assertRaises(ValueError):
            check_cover(row, data[:-10])
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "cover.jpg"
            put_file(path, data)
            put_file(path, data)
            with self.assertRaises(ValueError):
                put_file(path, b"different")
            self.assertEqual(path.read_bytes(), data)
