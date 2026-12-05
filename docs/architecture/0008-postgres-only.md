# ADR 0008: PostgreSQL only (SQLite support removed)

## Status

Accepted. Supersedes [ADR 0001](0001-dual-database-adapter.md).

## Context

ADR 0001 made the app run on either SQLite (the zero-dependency self-hosted
default) or Postgres (selected by `DATABASE_URL`). In practice:

- Production already runs on Postgres. SQLite was only exercised by
  self-hosters and by the default `mix test` run.
- Supporting two engines taxed every change: migrations had to be written
  adapter-portably (no Postgres-only types, table-rebuild migrations instead
  of `ALTER COLUMN`), raw-SQL code needed per-adapter placeholders and value
  encodings, and the E2EE migration/locking code carried a separate SQLite
  single-writer path with its own contention and compaction behaviour that
  could never be tested the way Postgres row locks can.
- The "no external dependency" advantage is small now: Postgres is a light
  sidecar container in `docker-compose.yml`, which is the documented
  self-hosting path anyway.

## Decision

- **PostgreSQL is a hard requirement.** `ecto_sqlite3`/`exqlite` are removed.
- **One real repo.** `DebtReliefTracker.Repo` is an ordinary
  `Ecto.Repo` (Postgres adapter). The facade, `Repo.Sqlite`, `Repo.Postgres`,
  `Repo.configured_repo/0`, `Repo.active_repo/0`, `Repo.set_active_repo/1`
  and the `:ecto_adapter` config key are gone.
- **Configuration.** `DATABASE_URL` is required in production (the release
  refuses to boot without it, like `SECRET_KEY_BASE`). SSL defaults on in
  production; `DATABASE_USE_SSL=false` for a plain-TCP sidecar.
  `DATABASE_PATH` is no longer read. In dev/test, `config/dev.exs` and
  `config/test.exs` default to `postgres`/`postgres` on `localhost`
  (`debt_relief_tracker_dev` / `debt_relief_tracker_test[N]`), overridable
  with `DATABASE_URL`.
- **Docker.** `docker-compose.yml` now contains the app and a
  `postgres:16-alpine` sidecar (named volume, healthcheck, not published to
  the host). `docker-compose.postgres.yml`, the `/data` volume and
  `DATABASE_PATH` in the `Dockerfile` are removed.
- **Migrations are untouched** apart from the module namespace
  (`DebtReliefTracker.Repo.Sqlite.Migrations.*` ->
  `DebtReliefTracker.Repo.Migrations.*`). Ecto records only the version in
  `schema_migrations`, so this is a no-op for existing databases. The
  adapter-portable shapes inside historical migrations (and their
  SQLite-related comments) stay as they are: they are already applied in
  production and rewriting them has risk and no benefit. New migrations may
  use Postgres-specific features freely.
- **Tests** run against Postgres only (`mix test` needs a reachable server;
  `scripts/pg_test.sh` provides a throwaway one). The SQLite-only branches
  and the SQLite compaction test are deleted; the E2EE race tests assert the
  Postgres guarantees (exactly one finalize winner, no tolerated raises).
  CI (`.github/workflows/ci.yml`) provides a `postgres:16` service container.
- **No data import.** Existing SQLite files are not migrated. See the README's
  "Upgrading from SQLite".

## Consequences

- Simpler code, simpler tests, and tests that match production.
- Self-hosters must run Postgres. The compose file makes that one command, but
  it is one more container, and a `pg_dump` replaces "copy the `.db` file" as
  the backup story (documented in the README).
- Existing SQLite self-hosters have no automatic upgrade path.
- ADRs 0005 and 0007 describe SQLite behaviour for the period it was
  supported; that text is historical.
