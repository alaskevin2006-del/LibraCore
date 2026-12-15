-- Complete backend v1. Apply only to a new, explicitly selected database.
-- Deliberately no CREATE DATABASE, USE, DROP or TRUNCATE.
CREATE TABLE schema_version (version INT PRIMARY KEY);
CREATE TABLE users (
 id BIGINT PRIMARY KEY AUTO_INCREMENT,
 username VARCHAR(64) COLLATE utf8mb4_bin NOT NULL UNIQUE,
 password_hash VARCHAR(255) NOT NULL,
 role ENUM('reader','admin') NOT NULL DEFAULT 'reader',
 display_name VARCHAR(100) NOT NULL,
 email VARCHAR(254) NULL,
 is_active BOOLEAN NOT NULL DEFAULT TRUE,
 created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE books (
 id BIGINT PRIMARY KEY AUTO_INCREMENT,
 isbn VARCHAR(20) NULL UNIQUE,
 title VARCHAR(255) NOT NULL,
 author VARCHAR(255) NOT NULL,
 publisher VARCHAR(255) NULL,
 category VARCHAR(100) NULL,
 published_on DATE NULL,
 description TEXT NULL,
 status ENUM('active','archived') NOT NULL DEFAULT 'active',
 created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 INDEX idx_books_status_category(status,category)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE book_copies (
 id BIGINT PRIMARY KEY AUTO_INCREMENT,
 book_id BIGINT NOT NULL,
 barcode VARCHAR(64) COLLATE utf8mb4_bin NOT NULL UNIQUE,
 status ENUM('available','borrowed','retired') NOT NULL DEFAULT 'available',
 created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 FOREIGN KEY(book_id) REFERENCES books(id) ON DELETE RESTRICT,
 INDEX idx_copies_book_status(book_id,status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE borrow_records (
 id BIGINT PRIMARY KEY AUTO_INCREMENT,
 copy_id BIGINT NOT NULL,
 reader_id BIGINT NOT NULL,
 status ENUM('active','returned') NOT NULL DEFAULT 'active',
 borrowed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 due_at DATETIME NOT NULL,
 returned_at DATETIME NULL,
 active_copy_id BIGINT GENERATED ALWAYS AS (CASE WHEN status='active' THEN copy_id ELSE NULL END) STORED,
 UNIQUE KEY uq_active_copy(active_copy_id),
 FOREIGN KEY(copy_id) REFERENCES book_copies(id) ON DELETE RESTRICT,
 FOREIGN KEY(reader_id) REFERENCES users(id) ON DELETE RESTRICT,
 CONSTRAINT chk_loan_return CHECK ((status='active' AND returned_at IS NULL) OR (status='returned' AND returned_at IS NOT NULL)),
 CONSTRAINT chk_loan_due CHECK (due_at >= borrowed_at),
 INDEX idx_loans_reader_status(reader_id,status),
 INDEX idx_loans_status_due(status,due_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE sessions (
 token_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
 user_id BIGINT NOT NULL,
 expires_at DATETIME NOT NULL,
 FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE,
 INDEX idx_sessions_expiry(expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
INSERT INTO schema_version VALUES(1);
