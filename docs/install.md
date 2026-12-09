# Installing

From an empty Linux host to an orchestrator agents can enrol with. Every command runs
from the root of this repository, as the user that will own `server/data`.

## 1. DNS

Point four names at the host, e.g.:

| Name | Used for |
|---|---|
| `api.example.com` | The orchestrator's API, which the panel calls |
| `mcp.example.com` | The MCP endpoint AI agents connect to |
| `nats.example.com` | NATS for agents, TLS on port 4443 |
| `nats-ws.example.com` | NATS over WebSocket, for the panel to follow jobs |

Behind Cloudflare, proxy the first two and leave the NATS names as DNS only: Cloudflare
does not carry raw TCP on 4443.

## 2. Traefik

```sh
cp traefik/config/traefik.yml.example traefik/config/traefik.yml
cp traefik/config/dynamic.yml.example traefik/config/dynamic.yml
```

Set `certificatesResolvers.letsencrypt.acme.email` in `traefik.yml`, then:

```sh
docker compose -f traefik/docker-compose.yml up -d
```

This creates `dooservice-edge`, the network Traefik, NATS and the orchestrator share.
Traefik reads Docker through a read-only socket proxy, never the socket itself.

## 3. NATS's root of trust

```sh
server/scripts/bootstrap-nats-trust.sh
cp server/data/nats/nats.conf.operator server/data/nats/nats.conf
```

It writes, under `server/data/nats/`, the server configuration, the orchestrator's own
identity (`orchestrator.creds`), and the two keys the orchestrator needs:
`account-signing-key.seed` and `account.public`. Copy `server/data/nats/trust/` somewhere
offline now: it holds the operator and account seeds, nothing regenerates them, and a
second run strands every identity issued from the first.

## 4. The orchestrator's settings

```sh
cp server/.env.example server/.env
cp server/config.toml.example server/data/config.toml
chmod 600 server/.env server/data/config.toml
```

In `server/.env`, the four host names, the uid:gid that owns `server/data`
(`id -u`:`id -g`) and, behind a proxy, `EDGE_SOURCE_RANGE`. In `server/data/config.toml`,
at least:

- `[server] public_url` and `frontend_url`, `[cors] origins`;
- `[session] secret`: `openssl rand -hex 32`;
- `[nats] account_signing_key` and `account_public_key` from step 3, `ws_url` and
  `agent_url` with your NATS names;
- `[auth.github]`, from a GitHub OAuth app whose callback is
  `https://API_HOST/api/v2/auth/github/callback`;
- `[network] client_address_header`, only when `EDGE_SOURCE_RANGE` lets nobody but your
  proxy reach the API.

`server/config.toml.example` describes each section; the orchestrator refuses to start on
a key it does not know, naming it.

## 5. First start

```sh
server/scripts/deploy.sh 24.114.0
```

It pulls the image, starts NATS and the orchestrator, and waits until the orchestrator
answers ready; the database is created on the first start. Then:

```sh
curl -fsS https://api.example.com/health/ready
```

## 6. Every night and every week

```sh
crontab -e
```

```
15 3 * * * /path/to/deploy/server/scripts/backup.sh
30 3 * * 0 /path/to/deploy/server/scripts/restore-drill.sh
```

See [operations](operations.md) for what each does, and for updating.
