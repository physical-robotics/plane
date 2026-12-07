#!/usr/bin/env bash
# Restore a backup folder (plane-db.dump + uploads.tar.gz) into a FRESH stack, then start everything.
#   ops/restore.sh /srv/backups/plane/20261207-2200
# Refuses to touch a database that already has tables.
set -euo pipefail
B=$(realpath "$1"); test -s "$B/plane-db.dump" && test -s "$B/uploads.tar.gz"
P="$(cd "$(dirname "$0")" && pwd)/plane.sh"
set -a; source "${PLANE_ENV:-$HOME/penguin/plane.env}"; set +a

$P up -d plane-db
until $P exec -T -e PGPASSWORD="$POSTGRES_PASSWORD" plane-db pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB" >/dev/null 2>&1; do sleep 2; done
tables=$($P exec -T -e PGPASSWORD="$POSTGRES_PASSWORD" plane-db psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc \
  "select count(*) from information_schema.tables where table_schema='public'")
[ "$tables" = 0 ] || { echo "ABORT: database already has $tables tables"; exit 1; }
$P exec -T -e PGPASSWORD="$POSTGRES_PASSWORD" plane-db pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --exit-on-error < "$B/plane-db.dump"

$P create plane-minio
docker run --rm -i --volumes-from "$($P ps -aq plane-minio)" alpine tar -xzf - -C /export < "$B/uploads.tar.gz"

$P up -d
echo "Started. Check: ops/plane.sh ps ; curl -sI http://127.0.0.1:${LISTEN_HTTP_PORT}/ | head -1"
