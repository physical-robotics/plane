#!/usr/bin/env bash
# docker compose for Plane built from this repo. Examples:
#   ops/plane.sh build            build all images from the current checkout
#   ops/plane.sh up -d            start / roll out
#   ops/plane.sh ps | logs -f api | exec plane-db psql -U plane
# PLANE_ENV (default ~/penguin/plane.env, kept OUTSIDE the repo), PLANE_TAG (default git describe),
# PLANE_PROJECT (default "plane"; use another name for a throwaway test stack).
set -euo pipefail
OPS="$(cd "$(dirname "$0")" && pwd)"
export PLANE_TAG="${PLANE_TAG:-$(git -C "$OPS/.." describe --tags --always --dirty)}"
exec docker compose -p "${PLANE_PROJECT:-plane}" --project-directory "$OPS" \
  -f "$OPS/../deployments/cli/community/docker-compose.yml" -f "$OPS/docker-compose.company.yml" \
  --env-file "${PLANE_ENV:-$HOME/penguin/plane.env}" "$@"
