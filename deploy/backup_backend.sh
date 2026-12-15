#!/usr/bin/env bash
set -euo pipefail
umask 077
backup_dir=/srv/libracore/runtime/backups/backend-v1
mkdir -p "$backup_dir"
exec 9>"$backup_dir/backup.lock"
flock -n 9 || exit 0
stamp=$(date -u +%Y%m%dT%H%M%SZ)
partial="$backup_dir/$stamp.sql.gz.partial"
trap 'rm -f -- "$partial"' EXIT
docker exec libracore-mysql sh -c \
  'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot --single-transaction --no-tablespaces libracore_v1' \
  | gzip > "$partial"
gzip -t "$partial"
mv -- "$partial" "$backup_dir/$stamp.sql.gz"
# Only this dedicated backup directory and exact backup suffix are eligible.
find "$backup_dir" -maxdepth 1 -type f -name '*.sql.gz' -mtime +14 -delete
printf '%s backup completed\n' "$stamp"
