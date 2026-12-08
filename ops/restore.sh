#!/usr/bin/env bash
# Restore a backup folder (plane-db.dump + uploads.tar.gz) into a FRESH stack, then start everything.
#   ops/restore.sh /srv/backups/plane/20261207-2200
# Refuses to touch a database that already has tables.
set -euo pipefail
B=$(realpath "$1")
[ -s "$B/plane-db.dump" ] && [ -s "$B/uploads.tar.gz" ] || { echo "ABORT: $B needs plane-db.dump and uploads.tar.gz"; exit 1; }
OPS="$(cd "$(dirname "$0")" && pwd)"; P="$OPS/plane.sh"
ENV_FILE="${PLANE_ENV:-$HOME/penguin/plane.env}"
# db credentials come from the db container's own env (not sourced here: that would also override
# LISTEN_HTTP_PORT etc. set by the caller, and put the password on the host command line)
DB='PGPASSWORD="$POSTGRES_PASSWORD" exec "$0" -h 127.0.0.1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" "$@"'

# Data written with other secrets is unreadable (sessions, encrypted instance config, MinIO): compare, never print
if [ -f "$B/plane.env" ]; then
  val() { grep -m1 "^$1=" "$2" | cut -d= -f2- || true; }
  for k in SECRET_KEY LIVE_SERVER_SECRET_KEY AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_S3_BUCKET_NAME; do
    [ "$(val $k "$B/plane.env")" = "$(val $k "$ENV_FILE")" ] || { echo "ABORT: $k differs between $B/plane.env and $ENV_FILE"; exit 1; }
  done
fi
# Images must already be built for this checkout: `up -d` would otherwise start a long build mid-cutover
TAG="${PLANE_TAG:-$(git -C "$OPS/.." describe --tags --always --dirty)}"
for i in backend frontend admin space live proxy; do
  docker image inspect "plane-pr/plane-$i:$TAG" > /dev/null 2>&1 || { echo "ABORT: image plane-pr/plane-$i:$TAG missing, run ops/plane.sh build"; exit 1; }
done

$P up -d plane-db
until $P exec -T plane-db sh -c "$DB" pg_isready >/dev/null 2>&1; do sleep 2; done
tables=$($P exec -T plane-db sh -c "$DB" psql -tAc "select count(*) from information_schema.tables where table_schema='public'")
[ "$tables" = 0 ] || { echo "ABORT: database already has $tables tables"; exit 1; }
# Uploads first (re-extracting is harmless), then the DB in one transaction: whatever fails, the
# database is still empty and the whole script can simply be re-run
$P create plane-minio
docker run --rm -i --volumes-from "$($P ps -aq plane-minio)" alpine tar -xzf - -C /export < "$B/uploads.tar.gz"
$P exec -T plane-db sh -c "$DB" pg_restore --single-transaction --no-owner --no-privileges --exit-on-error < "$B/plane-db.dump"

$P up -d
echo "Started. Check: ops/plane.sh ps ; curl -sI http://$($P port proxy 80)/ | head -1"
