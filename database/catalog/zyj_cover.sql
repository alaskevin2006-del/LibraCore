-- Only for the original zyj schema without schema_version. Run once.
-- On the versioned backend use database/v1/migrations/003_book_covers.sql instead.
ALTER TABLE books ADD COLUMN cover_url VARCHAR(2048) NULL;
