#!/usr/bin/env bash
#
# A copy of the orchestrator's database, checked whole, kept beside the deploy copies.
# Run daily from cron:
#
#   15 3 * * * /path/to/deploy/server/scripts/backup.sh
#
# The ten newest copies and every copy of the last 30 days are kept, as deploy.sh does.
set -euo pipefail

server="$(cd "$(dirname "$0")/.." && pwd)"
cd "${server}"

mkdir -p backups
chmod 700 backups
copy="backups/orch-daily-$(date -u +%Y%m%dT%H%M%SZ).db"
sqlite3 data/orch.db ".backup ${copy}"
chmod 600 "${copy}"
[ "$(sqlite3 "${copy}" "pragma integrity_check")" = "ok" ] || { echo "✗ ${copy} is not whole" >&2; exit 1; }

find backups -maxdepth 1 -type f -name 'orch-*.db' -printf '%T@ %p\n' | sort -rn | tail -n +11 | cut -d' ' -f2- \
    | while read -r old; do
        if [ -n "$(find "${old}" -mtime +30)" ]; then rm -f "${old}" "${old}-shm" "${old}-wal"; fi
    done
echo "✓ ${copy}"
