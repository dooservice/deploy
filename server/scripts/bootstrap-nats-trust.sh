#!/usr/bin/env bash
#
# Builds the NATS trust chain for operator mode: no shared password, every client signed.
#
#   OPERATOR  DooService
#     ├── SYS         system account, isolated
#     └── DOOSERVICE  application account — JetStream lives here
#           ├── signing key   the orchestrator mints user JWTs with this
#           └── orchestrator  the one client that cannot be handed an identity
#                             over NATS, because it is the thing doing the handing
#
# This builds the root of trust, once per NATS deployment. It does NOT issue
# agent credentials: the orchestrator does that, from profiles.agent(), when an
# agent enrols and every seven days after. Minting one here by hand means
# reproducing those permissions exactly, and getting it wrong produces an agent
# that connects, reports ready, and dies on its first subscribe.
#
# So you run this to stand up a new environment, or to rebuild after losing
# data/nats/trust/. Not to onboard a server.
#
# Runs nsc inside natsio/nats-box, so nothing is installed on the host. Output
# lands in server/data/nats/, beside the config the containers already mount;
# .gitignore excludes that whole directory.
#
# Refuses to run twice: a second run mints a different root of trust and silently
# invalidates every credential issued from the first.

set -euo pipefail

OPERATOR="DooService"
ACCOUNT="DOOSERVICE"

# Keep at or below the server-level jetstream{} block. The account JWT is what
# actually grants JetStream — a server block alone leaves the account without it,
# and JOBS/RESULTS then fail to create at runtime with an opaque error.
JS_DISK="2G"
JS_MEM="256M"

BOX_IMAGE="natsio/nats-box:latest"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
server_dir="$(cd "${here}/.." && pwd)"
out_dir="${server_dir}/data/nats"
trust_dir="${out_dir}/trust"
store_dir="${trust_dir}/nats/nsc"

if [ -d "${store_dir}" ]; then
  echo "error: ${store_dir} already exists." >&2
  echo "The trust chain is already built. Delete it only if you intend to" >&2
  echo "invalidate every credential ever issued from it." >&2
  exit 1
fi

mkdir -p "${trust_dir}" "${out_dir}"

# The image hardcodes NKEYS_PATH=/nsc/nkeys and XDG_DATA_HOME=/nsc, so the trust
# directory is mounted straight onto /nsc rather than fighting those defaults.
nsc_box() {
  docker run --rm \
    --user "$(id -u):$(id -g)" \
    -v "${trust_dir}:/nsc" \
    -e HOME=/nsc \
    "${BOX_IMAGE}" \
    sh -c "$1"
}

echo "==> Creating operator ${OPERATOR} and its system account"
nsc_box "nsc add operator --name ${OPERATOR} --sys >/dev/null"

echo "==> Creating application account ${ACCOUNT}"
nsc_box "nsc add account --name ${ACCOUNT} >/dev/null"

echo "==> Granting JetStream to ${ACCOUNT} (disk ${JS_DISK}, memory ${JS_MEM})"
nsc_box "nsc edit account ${ACCOUNT} \
    --js-disk-storage ${JS_DISK} \
    --js-mem-storage ${JS_MEM} \
    --js-streams -1 \
    --js-consumer -1 >/dev/null"

echo "==> Generating the account signing key"
# The orchestrator signs with this, never with the account root key. A leaked
# signing key is revoked by dropping it from the account; a leaked root key means
# rebuilding the account and everything under it.
nsc_box "nsc edit account ${ACCOUNT} --sk generate >/dev/null"

echo "==> Issuing the orchestrator's own credentials"
# These subjects must match profiles.orchestrator() in the orchestrator, and a test
# compares the two. They drifted apart once — the code knew the orchestrator had to hear
# a listener, this list did not, and the server refused the subscription while the process
# reported itself healthy. To change them, change the profile and then this list, or run
# scripts/reissue-orchestrator-creds.sh, which asks the deployed image for it.
nsc_box "
  set -e
  nsc add user --account ${ACCOUNT} --name orchestrator \
    --allow-sub 'results.>' --allow-sub 'agents.>' --allow-sub '_INBOX.>' --allow-sub '_R_.>' \
    --allow-sub 'console.*.*.evt' \
    --allow-pub 'jobs.>'    --allow-pub 'query.>'  --allow-pub '\$JS.API.>' \
    --allow-pub '\$JS.ACK.>' --allow-pub '_INBOX.>' >/dev/null
  nsc generate creds --account ${ACCOUNT} --name orchestrator > /nsc/orchestrator.creds
"

echo "==> Rendering the operator block for a memory resolver"
# Accounts are few and static, so they are preloaded straight into the config. No
# resolver service to run, and adding an agent never touches this file.
nsc_box "nsc generate config --mem-resolver > /nsc/operator-block.conf"

echo "==> Collecting the keys the orchestrator needs"
# Two different keys, and mixing them up is silent: the JWTs still sign, and the
# server rejects every one of them because `issuer_account` names something that
# is not an account.
#
#   account_signing_key  the seed the orchestrator signs with
#   account_public_key   the account those signatures speak for
nsc_box "
  set -e
  sk=\$(nsc describe account ${ACCOUNT} --field 'nats.signing_keys[0]' | tr -d '\"')
  find /nsc/nkeys -name \"\$sk.nk\" -exec cat {} \; > /nsc/account-signing-key.seed
  nsc describe account ${ACCOUNT} --field 'sub' | tr -d '\"' > /nsc/account.public
  test -s /nsc/account-signing-key.seed
  test -s /nsc/account.public
"

for artefact in account.public account-signing-key.seed orchestrator.creds; do
  mv "${trust_dir}/${artefact}" "${out_dir}/${artefact}"
done
chmod 600 "${out_dir}/account-signing-key.seed" "${out_dir}/orchestrator.creds"

echo "==> Assembling the deployable nats.conf"
{
  cat <<'HEADER'
# NATS server configuration for DooService — operator mode.
#
# Generated by scripts/bootstrap-nats-trust.sh. The operator and account JWTs
# below are public documents: they carry identity and limits, never a private key.
#
# Adding an agent does NOT touch this file. The orchestrator signs a user JWT with
# the DOOSERVICE signing key and the server validates the signature against the
# account preloaded here. Only a change to the accounts themselves — new account,
# new limits, revocation list — means editing and reloading this.

HEADER
  cat "${trust_dir}/operator-block.conf"
  cat <<HEADER

# Server-wide ceiling. The per-account grant in the DOOSERVICE JWT is what
# actually enables JetStream; this block only bounds it and says where it lives.
jetstream {
  store_dir:        /data/nats/jetstream
  max_memory_store: ${JS_MEM}B
  max_file_store:   ${JS_DISK}B
}

websocket {
  port:   9222
  no_tls: true   # TLS terminated by reverse proxy
}

http_port: 8222
HEADER
} > "${out_dir}/nats.conf.operator"

cat <<SUMMARY

Done. In ${out_dir}:

  nats.conf.operator        becomes nats.conf at the cutover
  orchestrator.creds        mount at /data/nats/orchestrator.creds, then
                            [nats] creds_path
  account-signing-key.seed  SECRET — [nats] account_signing_key
  account.public            [nats] account_public_key

The last two are different keys. One signs; the other names the account those
signatures speak for. Swapping them is accepted everywhere except the server,
which rejects every credential minted from them.

Agents are not issued here. They receive an identity when they enrol and a fresh
one every seven days, both from the orchestrator.

Back up ${trust_dir} offline, now. It holds the operator and account seeds, it is
not needed at runtime, and nothing regenerates it: a second run of this script
mints a different root of trust and strands everything issued from the first.
SUMMARY
