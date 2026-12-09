#!/usr/bin/env bash
#
# Proves the newest copy can be restored: opened in a scratch directory, checked whole,
# and holding what a working orchestrator holds. Nothing live is touched. Run weekly:
#
#   30 3 * * 0 /path/to/deploy/server/scripts/restore-drill.sh
set -euo pipefail

server="$(cd "$(dirname "$0")/.." && pwd)"
newest="$(find "${server}/backups" -maxdepth 1 -type f -name 'orch-*.db' -printf '%T@ %p\n' | sort -rn | head -1 | cut -d' ' -f2-)"
[ -n "${newest}" ] || { echo "✗ no copy to restore" >&2; exit 1; }

scratch="$(mktemp -d)"
trap 'rm -rf "${scratch}"' EXIT
cp "${newest}" "${scratch}/orch.db"

[ "$(sqlite3 "${scratch}/orch.db" "pragma integrity_check")" = "ok" ] || { echo "✗ ${newest} is not whole" >&2; exit 1; }
for table in users organizations agents project_agents tortoise_migrations; do
    rows="$(sqlite3 "${scratch}/orch.db" "select count(*) from ${table}")"
    [ "${rows}" -gt 0 ] || { echo "✗ ${newest}: ${table} is empty" >&2; exit 1; }
done
echo "✓ ${newest} restores: $(sqlite3 "${scratch}/orch.db" "select count(*) from agents") servers, $(sqlite3 "${scratch}/orch.db" "select count(*) from project_agents") projects, $(sqlite3 "${scratch}/orch.db" "select count(*) from users") users"
