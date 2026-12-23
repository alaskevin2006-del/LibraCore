-- Additive migration after 002; preserves all existing books. Apply once with migration account.
ALTER TABLE books ADD COLUMN cover_url VARCHAR(2048) NULL;
INSERT INTO schema_version VALUES(3);
