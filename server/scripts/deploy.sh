#!/usr/bin/env bash
#
# Deploy one version of the orchestrator, and go back by itself if it does not come up.
#
#   server/scripts/deploy.sh 24.114.0
#   server/scripts/deploy.sh 1.2.0 registry.example.com/team/orchestrator
#
# The image is kept in server/.env as ORCH_IMAGE beside ORCH_VERSION; without a second
# argument the deployed image stays, and a failed start puts back both.
#
# A consistent copy of the database first, checked whole, the image pulled before anything
# stops, the version written to server/.env, and then the readiness probe for up to two
# minutes. If it never answers ready, the previous version is put back. The copy stays in
# server/backups in case a migration has to be undone by hand: the ten newest copies and
# every copy of the last 30 days are kept, readable by this user only; older ones go.
set -euo pipefail

version="${1:?usage: deploy.sh X.Y.Z [image]}"
server="$(cd "$(dirname "$0")/.." && pwd)"
cd "${server}"

previous="$(sed -n 's/^ORCH_VERSION=//p' .env)"
previous_image="$(sed -n 's/^ORCH_IMAGE=//p' .env)"
previous_image="${previous_image:-ghcr.io/dooservice/orchestrator}"
image="${2:-${previous_image}}"
running="$(docker inspect dooservice-orchestrator --format '{{.Config.Image}}' 2>/dev/null || true)"
[ "${running}" != "${image}:${version}" ] || { echo "✓ ${image}:${version} is already deployed"; exit 0; }
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
copy="backups/orch-before-${version}-${stamp}.db"

echo "→ ${previous_image}:${previous:-none} → ${image}:${version}"
docker pull "${image}:${version}"

mkdir -p backups
chmod 700 backups
if [ -f data/orch.db ]; then
    sqlite3 data/orch.db ".backup ${copy}"
    chmod 600 "${copy}"
    [ "$(sqlite3 "${copy}" "pragma integrity_check")" = "ok" ] || { echo "✗ the copy is not whole; nothing changed"; exit 1; }
    echo "→ database copied to ${copy}, checked whole"
else
    echo "→ no database yet: the first start creates it"
fi
find backups -maxdepth 1 -type f -name 'orch-*.db' -printf '%T@ %p\n' | sort -rn | tail -n +11 | cut -d' ' -f2- \
    | while read -r old; do
        if [ -n "$(find "${old}" -mtime +30)" ]; then rm -f "${old}" "${old}-shm" "${old}-wal"; fi
    done

set_image() {
    if grep -q '^ORCH_IMAGE=' .env; then
        sed -i "s#^ORCH_IMAGE=.*#ORCH_IMAGE=$1#" .env
    else
        echo "ORCH_IMAGE=$1" >> .env
    fi
}

set_image "${image}"
sed -i "s/^ORCH_VERSION=.*/ORCH_VERSION=${version}/" .env
docker compose up -d orchestrator

ready() {
    docker exec dooservice-orchestrator curl -fs --max-time 3 http://localhost:3000/health/ready >/dev/null 2>&1
}

for _ in $(seq 1 40); do
    if ready; then
        echo "✓ ${version} is up and ready"
        exit 0
    fi
    sleep 3
done

echo "✗ ${image}:${version} did not become ready; going back to ${previous_image}:${previous}"
docker logs --tail 40 dooservice-orchestrator || true
if [ -n "${previous}" ]; then
    set_image "${previous_image}"
    sed -i "s/^ORCH_VERSION=.*/ORCH_VERSION=${previous}/" .env
    docker compose up -d orchestrator
    echo "  ${previous} restored. If ${version} ran a migration ${previous} cannot read, restore ${copy}:"
    echo "  docker compose stop orchestrator && cp ${copy} data/orch.db && docker compose up -d orchestrator"
fi
exit 1
