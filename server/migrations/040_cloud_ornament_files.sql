BEGIN;

-- A user's own bookcase ornaments sync as cloud files: one file per ornament (meta.ornamentId), holding its
-- image and settings. They share the account's storage and download quota.
ALTER TABLE cloud_files DROP CONSTRAINT IF EXISTS cloud_files_kind_check;
ALTER TABLE cloud_files ADD CONSTRAINT cloud_files_kind_check
  CHECK (kind IN ('BOOK','FONT','SOURCE','THEME','ORNAMENT'));
ALTER TABLE cloud_file_tombstones DROP CONSTRAINT IF EXISTS cloud_file_tombstones_kind_check;
ALTER TABLE cloud_file_tombstones ADD CONSTRAINT cloud_file_tombstones_kind_check
  CHECK (kind IN ('BOOK','FONT','SOURCE','THEME','ORNAMENT'));

COMMIT;
