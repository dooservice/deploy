# Dooservice deploy

Everything needed to run the Dooservice platform on one Linux host: the
[orchestrator](https://github.com/dooservice/orchestrator), the NATS server agents talk to,
and Traefik in front of both, with Let's Encrypt certificates. The servers that run Odoo
are separate machines: each runs the [agent](https://github.com/dooservice/agent) and
dials this host.

```
                 ┌──────────── this host ────────────┐
 panel ──HTTPS──▶│ Traefik ──▶ orchestrator ──▶ NATS │◀──TLS:4443── agents
                 │   :80 :443 :4443      SQLite      │
                 └───────────────────────────────────┘
```

| Path | What it is |
|---|---|
| `traefik/` | The proxy: `docker-compose.yml`, and its configuration under `config/` |
| `server/docker-compose.yml` | NATS and the orchestrator |
| `server/.env.example` | Host names, image and version: copy to `server/.env` |
| `server/config.toml.example` | The orchestrator's settings: copy to `server/data/config.toml` |
| `server/nats.conf.example` | The shape of NATS's configuration; the bootstrap writes the real one |
| `server/scripts/` | Bootstrap, deploy, backup and the restore drill |
| `docs/` | [Installing](docs/install.md) and [operating](docs/operations.md) |

Nothing a host keeps at run time is in git: `server/.env`, `server/data/` (configuration,
database, NATS's root of trust) and `server/backups/` are ignored.

## Requirements

- Linux with Docker Engine and the Compose plugin, and `sqlite3` for the scripts.
- Ports 80, 443 and 4443 reachable from the internet.
- Four DNS names pointing at the host: the API, its MCP host, NATS for agents and NATS
  over WebSocket for the panel.
- A GitHub OAuth app for signing in.

Start with [docs/install.md](docs/install.md).

## Releases

This repository has no versions of its own. `server/.env` names the orchestrator release a
host runs, and `server/scripts/deploy.sh X.Y.Z` moves it to another one and back if it does
not come up. Orchestrator releases are listed at
<https://github.com/dooservice/orchestrator/releases>.

## License

Copyright (C) 2024-2026 Dooservice.

Licensed under the [Apache License 2.0](LICENSE). The orchestrator and the agent this
deploys are licensed separately, under the AGPL-3.0-or-later.

"Dooservice" and its logo are trademarks and are not covered by the license: see
[TRADEMARK.md](TRADEMARK.md). Contributions require the [Contributor License Agreement](CLA.md).
