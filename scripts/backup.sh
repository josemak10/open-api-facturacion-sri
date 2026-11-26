#!/usr/bin/env bash
# Daily backup of the SRI invoicing platform: the PostgreSQL database and the
# xmls, pdfs and certs folders. Electronic documents are kept for seven years
# (SRI), so the monthly copies (made on day 01) are kept 84 months and the
# daily database dumps 35 days.
#
# This only writes to BACKUP_DIR on the same server: copy that folder to
# another place (provider backups, object storage, another server) so a lost
# server does not lose its backups. certs/ holds the issuers' .p12 signatures:
# BACKUP_DIR is created with mode 700.
#
# Usage (as root, from cron):
#   BACKUP_DIR=/opt/backups/sri DATA_DIR=/opt/data /opt/open-api-facturacion-sri/scripts/backup.sh
# Cron example (03:15 every day):
#   15 3 * * * BACKUP_DIR=/opt/backups/sri DATA_DIR=/opt/data /opt/open-api-facturacion-sri/scripts/backup.sh >> /var/log/sri-backup.log 2>&1
#
# Restore the database into an EMPTY database (see the go-live guide):
#   gunzip -c <dump>.sql.gz | docker exec -i open-api-postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
set -euo pipefail

BACKUP_DIR="${BACKUP_DIR:?BACKUP_DIR is required}"
DATA_DIR="${DATA_DIR:-/opt/data}"
PG_CONTAINER="${PG_CONTAINER:-open-api-postgres}"
DAILY_DAYS="${DAILY_DAYS:-35}"
MONTHLY_DAYS="${MONTHLY_DAYS:-2557}" # 84 months

TODAY="$(date +%F)"
umask 077
mkdir -p "$BACKUP_DIR/daily" "$BACKUP_DIR/monthly"
chmod 700 "$BACKUP_DIR"

log() { echo "$(date '+%F %T') $*"; }

# 1. Database: plain SQL dump, compressed. Written to a temporary name first
# so a failed dump never leaves a file that looks complete.
dump="$BACKUP_DIR/daily/db-$TODAY.sql.gz"
docker exec "$PG_CONTAINER" sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner' \
  | gzip > "$dump.partial"
mv "$dump.partial" "$dump"
log "database dump: $dump ($(du -h "$dump" | cut -f1))"

# 2. Files: one archive of the document folders that exist.
folders=()
for folder in xmls pdfs certs; do
  [ -d "$DATA_DIR/$folder" ] && folders+=("$folder")
done
if [ "${#folders[@]}" -gt 0 ]; then
  files="$BACKUP_DIR/daily/files-$TODAY.tar.gz"
  tar -czf "$files.partial" -C "$DATA_DIR" "${folders[@]}"
  mv "$files.partial" "$files"
  log "files archive: $files (${folders[*]})"
else
  log "no document folders found in $DATA_DIR"
fi

# 3. Monthly copies on day 01, kept seven years.
if [ "$(date +%d)" = "01" ]; then
  cp "$BACKUP_DIR/daily/"*"-$TODAY."* "$BACKUP_DIR/monthly/"
  log "monthly copy saved"
fi

# 4. Retention.
find "$BACKUP_DIR/daily" -type f -mtime +"$DAILY_DAYS" -delete
find "$BACKUP_DIR/monthly" -type f -mtime +"$MONTHLY_DAYS" -delete
log "backup finished"
