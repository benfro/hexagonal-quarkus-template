#!/usr/bin/env bash
# Wipes the local-db Postgres container and its data volume, then recreates both from scratch
# (same invocation as the README "Run" section), so init-db.sql reruns on a fresh, empty
# data directory. Use when you want to start completely over, not just restart the app.
set -euo pipefail

if command -v docker >/dev/null 2>&1; then
  engine=docker
elif command -v podman >/dev/null 2>&1; then
  engine=podman
else
  echo "Neither docker nor podman found on PATH." >&2
  exit 1
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

"$engine" rm -f order-service-db >/dev/null 2>&1 || true
"$engine" volume rm order-service-db-data >/dev/null 2>&1 || true

"$engine" run -d --name order-service-db -p 5432:5432 \
  -e POSTGRES_PASSWORD=postgres \
  -v order-service-db-data:/var/lib/postgresql \
  -v "${script_dir}/init-db.sql:/docker-entrypoint-initdb.d/init-db.sql:ro" \
  postgres:18

echo "order-service-db reset and recreated (engine: ${engine})."
