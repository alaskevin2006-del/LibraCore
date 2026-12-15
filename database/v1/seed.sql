-- Fictional catalog only; accounts are provisioned using libracore-admin.
-- This is a one-time fixture for an empty v1 database, not a reset script.
INSERT INTO books (id,isbn,title,author,publisher,category,published_on) VALUES
(1,'DEMO-001','软件工程导论','示例作者甲','教学出版社','计算机','2022-05-01'),
(2,'DEMO-002','C++ 程序设计','示例作者乙','教学出版社','计算机',NULL),
(3,'DEMO-003','数据库系统','示例作者丙',NULL,'计算机',NULL),
(4,'DEMO-004','计算机网络','示例作者丁',NULL,'计算机',NULL),
(5,'DEMO-005','操作系统','示例作者戊',NULL,'计算机',NULL),
(6,'DEMO-006','数据结构','示例作者己',NULL,'计算机',NULL),
(7,'DEMO-007','算法设计','示例作者庚',NULL,'计算机',NULL),
(8,'DEMO-008','离散数学','示例作者辛',NULL,'数学',NULL),
(9,'DEMO-009','线性代数','示例作者壬',NULL,'数学',NULL),
(10,'DEMO-010','概率论','示例作者癸',NULL,'数学',NULL),
(11,'DEMO-011','文学阅读','示例作者甲',NULL,'文学',NULL),
(12,'DEMO-012','世界历史','示例作者乙',NULL,'历史',NULL),
(13,'DEMO-013','科学方法','示例作者丙',NULL,'科学',NULL),
(14,'DEMO-014','工程实践','示例作者丁',NULL,'工程',NULL),
(15,'DEMO-015','技术写作','示例作者戊',NULL,'写作',NULL);
INSERT INTO book_copies(book_id,barcode) SELECT id,CONCAT('DEMO-',LPAD(id,4,'0'),'-A') FROM books;
INSERT INTO book_copies(book_id,barcode) SELECT id,CONCAT('DEMO-',LPAD(id,4,'0'),'-B') FROM books;
