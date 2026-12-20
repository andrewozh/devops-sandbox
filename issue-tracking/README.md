# Issue tracking

Local [It's a Plan](https://itsaplan.dev) instance used to plan DevOps Sandbox. The decision, requirements and the model are in [ISSUE-TRACKING.md](../ISSUE-TRACKING.md).

## Where it runs

The instance runs on the Floci Kubernetes cluster as the Argo CD application `itsaplan` (`applications/itsaplan`). Web: <https://issues.home.lab> (http redirects to https). API: <https://issues.home.lab/api>. The database is in CloudNativePG, and the secrets are in Vault (`common/itsaplan/*`).

The runner stays on this machine (`bin/itsaplan-runner.sh`) and polls the API URL above. The certificate comes from the project's private CA, so the script starts Node with `--use-system-ca`. The Docker stack below is stopped and kept as a fallback; its data volumes still exist and `.local/backups/itsaplan/` holds the last backup.

## Requirements

- Docker with Compose v2
- `git`, `curl`, `python3`

## Commands

```bash
./issue-tracking/itsaplan.sh install      # clone the pinned version, generate secrets
./issue-tracking/itsaplan.sh start        # start and wait for the API
./issue-tracking/itsaplan.sh status
./issue-tracking/itsaplan.sh logs [api]
./issue-tracking/itsaplan.sh backup       # database + attachments + .env
./issue-tracking/itsaplan.sh restore <dir>
./issue-tracking/itsaplan.sh upgrade 2.0.0
./issue-tracking/itsaplan.sh runner start # agent runner in the background (also: stop, status, logs)
./issue-tracking/itsaplan.sh stop
./issue-tracking/itsaplan.sh destroy      # removes containers and data volumes
```

Web: <http://localhost:3001>. API: <http://localhost:3000> (reference at `/docs`).

## Where things live

Generated data and secrets are not committed. Most of it is under `.local/`, which is git-ignored. `itsaplan-agent/` is the one exception: it sits in this folder, and its own `.gitignore` excludes everything but itself.

- `.local/itsaplan/` - the cloned release, `.env` with generated secrets, and `api-token`.
- `.local/backups/itsaplan/<timestamp>/` - `db.dump`, `files.tgz`, `env`, `version`. The newest 14 are kept (`KEEP_BACKUPS`).
- `itsaplan-agent/` - the agent runner's files: `agent-key`, `itsaplan-runner.json`, `mcp.json`, and while the runner is started with `runner start`, `runner.pid` and `runner.log`.
- Data volumes: `itsaplan_postgres-data`, `itsaplan_minio-data`, `itsaplan_db-backups`.

## Notes

- The version is pinned in `.env` (`VERSION`) and the clone is checked out at the matching git tag. The project is young and may have breaking changes, so upgrade deliberately: `upgrade` takes a backup first.
- Keep the `env` file from a backup. `APP_ENCRYPTION_KEY` is needed to decrypt stored credentials after a restore.
- The runner (`@itsaplan/runner`) lets the instance start a local Claude agent. `runner start` runs `bin/itsaplan-runner.sh` of the tmwf project root, detached from the shell, so start the instance first. It reads `itsaplan-agent/itsaplan-runner.json`, whose `command` is `bin/itsaplan-tmwf-run.sh`. Run `runner start` from a normal terminal, not from inside an agent.
- Telemetry is disabled (`TELEMETRY_DISABLED=1`).
- The first account registered becomes the instance admin. Close registration afterwards in god mode under **Authentication**.
- API calls use the `x-api-key` header. The API is rate limited and answers 429 as 500 under bursts, so scripts need a pause and retry.
- A personal API key is created under Account settings and can be kept in `.local/itsaplan/api-token`.
