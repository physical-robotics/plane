#!/usr/bin/env bash
# Consistent backup of the running stack: pg_dump + MinIO uploads + plane.env, kept KEEP_DAYS days.
# cron:  15 2 * * *  $HOME/penguin/plane/ops/backup.sh >> $HOME/plane-backup.log 2>&1
set -euo pipefail
P="$(cd "$(dirname "$0")" && pwd)/plane.sh"
ENV_FILE="${PLANE_ENV:-$HOME/penguin/plane.env}"
DEST="${DEST:-/srv/backups/plane}"; KEEP_DAYS="${KEEP_DAYS:-14}"
OUT="$DEST/$(date +%Y%m%d-%H%M)"; mkdir -p "$OUT"
set -a; source "$ENV_FILE"; set +a

$P exec -T -e PGPASSWORD="$POSTGRES_PASSWORD" plane-db pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc > "$OUT/plane-db.dump"
docker run --rm --volumes-from "$($P ps -q plane-minio)" alpine tar -czf - -C /export . > "$OUT/uploads.tar.gz"
cp "$ENV_FILE" "$OUT/"; chmod -R go-rwx "$OUT"
find "$DEST" -mindepth 1 -maxdepth 1 -type d -mtime +"$KEEP_DAYS" -exec rm -rf {} +
echo "$(date) backup OK -> $OUT ($(du -sh "$OUT" | cut -f1))"
