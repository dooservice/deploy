#!/usr/bin/env bash
#
# Issues the orchestrator's own NATS identity again, from the profile in the code it runs.
#
#   server/scripts/reissue-orchestrator-creds.sh
#
# Run it when a release grants the orchestrator new subjects, or after turning
# `[cluster] enabled` on. The deployed image prints the identity (`nats-self`), signed with
# the account signing key in data/config.toml; the previous file is kept beside it, and the
# orchestrator is restarted to connect with the new one. The identity has no expiry on
# purpose: nothing renews the orchestrator, and an expired one would take the renewal of
# every agent down with it.
set -euo pipefail

server="$(cd "$(dirname "$0")/.." && pwd)"
cd "${server}"

target="data/nats/orchestrator.creds"
fresh="$(mktemp "${target}.XXXXXX")"
trap 'rm -f "${fresh}"' EXIT

docker compose run --rm --no-deps -T orchestrator dooservice-orchestrator nats-self > "${fresh}"
grep -q -- "-----BEGIN NATS USER JWT-----" "${fresh}" || { echo "✗ nats-self printed no identity; nothing changed" >&2; exit 1; }

if [ -f "${target}" ]; then
    cp -p "${target}" "${target}.$(date -u +%Y%m%dT%H%M%SZ).bak"
fi
chmod 600 "${fresh}"
mv "${fresh}" "${target}"
trap - EXIT
docker compose restart orchestrator
echo "✓ ${target} issued again; the orchestrator restarted with it"
