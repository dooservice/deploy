# Operating

## Updating the orchestrator

```sh
server/scripts/deploy.sh 24.115.0
```

In order, and stopping at the first thing that fails:

1. Pulls the image before anything stops.
2. Copies the database with SQLite's online backup into `server/backups/` and checks the
   copy whole.
3. Writes the version, and the image when one is given, to `server/.env`, and recreates the
   orchestrator.
4. Waits up to two minutes for `/health/ready`. If it never answers, it puts back the
   previous version and image, and prints how to restore the copy if the new release had
   already migrated the database.

Running it with the version already deployed does nothing. A second argument changes the
image: `server/scripts/deploy.sh 1.2.0 registry.example.com/team/orchestrator`.

A setting the previous version does not know blocks the way back: add new keys to
`data/config.toml` once the new version is up, then restart it with
`docker compose -f server/docker-compose.yml restart orchestrator`.

## Backups

`server/scripts/backup.sh` copies the database into `server/backups/orch-daily-*.db`,
checks it whole and prunes: the ten newest copies and every copy of the last 30 days are
kept, readable by the owner only. Deploy copies (`orch-before-*.db`) share that rotation.

`server/scripts/restore-drill.sh` proves the newest copy restores: it opens it in a scratch
directory, checks it whole and checks that the tables a working orchestrator fills are not
empty. Nothing live is touched.

These copies live on the same disk. Copy `server/backups/` and `server/data/nats/trust/`
off the host as well.

### Restoring

```sh
docker compose -f server/docker-compose.yml stop orchestrator
cp server/backups/orch-before-24.115.0-20261209T120000Z.db server/data/orch.db
rm -f server/data/orch.db-wal server/data/orch.db-shm
docker compose -f server/docker-compose.yml up -d orchestrator
```

## The orchestrator's NATS identity

A release that grants the orchestrator new NATS subjects says so in its changelog. Then:

```sh
server/scripts/reissue-orchestrator-creds.sh
```

It asks the deployed image for a new identity (`nats-self`), keeps the previous file beside
it and restarts the orchestrator. Agents are never issued here: they receive an identity
when they enrol and a new one every seven days, from the orchestrator.

## Logs

```sh
docker logs -f dooservice-orchestrator
docker logs -f dooservice-nats
docker logs -f dooservice-proxy
```

Every container keeps five files of 50 MB.

## Cloudflare in front

Proxy the API and MCP names, set `EDGE_SOURCE_RANGE` in `server/.env` to the ranges at
<https://www.cloudflare.com/ips>, comma-separated, and `[network] client_address_header =
"cf-connecting-ip"` in `data/config.toml`. Without the first, anybody could reach the API
directly and write that header themselves. Check the ranges now and then: Cloudflare
publishes changes there.
