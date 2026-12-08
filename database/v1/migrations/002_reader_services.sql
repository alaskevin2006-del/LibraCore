-- Additive migration from schema 1. Existing books, loans and sessions are preserved.
-- Run with a migration account after backup; runtime account needs no DDL permission.
CREATE TABLE favorites (
 user_id BIGINT NOT NULL,
 book_id BIGINT NOT NULL,
 created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 PRIMARY KEY(user_id,book_id),
 FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
 FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE announcements (
 id BIGINT PRIMARY KEY AUTO_INCREMENT,
 title VARCHAR(200) NOT NULL,
 body TEXT NOT NULL,
 created_by BIGINT NOT NULL,
 status ENUM('published','archived') NOT NULL DEFAULT 'published',
 published_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
 FOREIGN KEY(created_by) REFERENCES users(id) ON DELETE RESTRICT,
 INDEX idx_announcements_status_id(status,id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
INSERT INTO schema_version VALUES(2);
