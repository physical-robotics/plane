#!/usr/bin/env bash
# Consistent backup of the running stack: pg_dump + MinIO uploads + plane.env, kept KEEP_DAYS days.
# cron:  15 2 * * *  $HOME/penguin/plane/ops/backup.sh >> $HOME/plane-backup.log 2>&1
set -euo pipefail
umask 077  # backups hold every secret and all data
P="$(cd "$(dirname "$0")" && pwd)/plane.sh"
ENV_FILE="${PLANE_ENV:-$HOME/penguin/plane.env}"
DEST="${DEST:-/srv/backups/plane}"; KEEP_DAYS="${KEEP_DAYS:-14}"
OUT="$DEST/$(date +%Y%m%d-%H%M)"; TMP="$OUT.partial"; mkdir -p "$TMP"

# Written to *.partial and renamed only when complete, so a failed run never looks like a backup
# credentials come from the db container's own env: nothing secret on the host command line
$P exec -T plane-db sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" pg_dump -h 127.0.0.1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$TMP/plane-db.dump"
$P exec -T plane-db pg_restore -l < "$TMP/plane-db.dump" > /dev/null  # archive is complete and readable
docker run --rm --volumes-from "$($P ps -aq plane-minio)" alpine tar -czf - -C /export --exclude=./.minio.sys/tmp . > "$TMP/uploads.tar.gz"
cp "$ENV_FILE" "$TMP/plane.env"  # restore.sh compares its secrets against the target env
mv "$TMP" "$OUT"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -mtime +"$KEEP_DAYS" -exec rm -rf {} +
echo "$(date) backup OK -> $OUT ($(du -sh "$OUT" | cut -f1))"
