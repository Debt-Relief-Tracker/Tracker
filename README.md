# DebtReliefTracker

A self-hosted personal debt payoff tracker focused on **freeing up monthly
cash flow as fast as possible**. Built with Phoenix LiveView; ships as a
single Docker image (with PostgreSQL as a sidecar container), and works
fully single-user with no login, or shared between people via an external
OIDC provider.

> On first run the app seeds a few **placeholder debts** so the dashboard
> isn't empty. Edit or delete them in the UI to match your own -- your real
> data is saved in your PostgreSQL database.

## Features

**Tracking**
- Per-debt cards with balance, APR, minimum payment, and progress to payoff
- Log a single payment to one account, or log all balances at once
- Payment history showing which account each entry was applied to
- Dark and light themes (remembers your choice; respects system preference)

**Dynamic minimum payments**
- Revolving cards (credit cards) compute their minimum as
  `max(floor, rate% × balance)`, so it floats down automatically as you pay
  it off
- Installment loans (auto loans, payment plans, BNPL) use a fixed monthly
  payment, optionally with a due day and auto-logged payments (off, confirm
  first, or fully automatic)
- Each debt's type, rate, and floor are editable per debt

**Interest modeling**
- Revolving-card balances accrue an estimated interest overlay between
  statements (marked `est.`), which reconciles whenever you log an actual
  balance
- Installment loans follow their fixed schedule and don't accrue an estimate
- Lifetime interest paid and "interest saved" vs. an interest-only baseline

**Payoff strategy & planning**
- Three payoff orders compared side by side: **Cash flow** (most monthly
  payment freed per dollar), **Snowball** (smallest balance first), and
  **Avalanche** (least total interest)
- Month-by-month simulation projects real payoff dates and total interest at
  your chosen monthly budget
- A "this month" action card tells you exactly what to pay and to which
  account
- "Monthly payments freed over time" chart visualizes the cash flow you're
  buying back
- Windfall allocator: enter a lump sum and see it cascade down your payoff
  order with the interest/time saved
- Low-rate installment loans can be excluded from the payoff plan while
  still counting toward your totals

**Financial health**
- Credit utilization per card and overall (when credit limits are entered)
- Interest-vs-principal breakdown of everything you've paid, and a full
  activity log of every change
- Multi-currency display (`USD`/`EUR`/`GBP`/`CAD`/`AUD`/`JPY`)
- CSV export of your debts and payment history

All charts are real [Chart.js](https://www.chartjs.org/) charts, bundled
locally via esbuild -- no CDN, so the dashboard works fully offline/self-hosted.

## Accounts & sharing

By default there's **no login** -- a single implicit workspace holds all
your debts, and the app looks and behaves like a single-user tool. Point it
at an external OIDC provider (`OIDC_ISSUER`, `OIDC_CLIENT_ID`,
`OIDC_CLIENT_SECRET`) to turn on real login: each person gets their own
workspace, and an owner can share theirs with another logged-in person by
email (from the dashboard header). See
[`docs/architecture/0002-auth-and-sharing-model.md`](docs/architecture/0002-auth-and-sharing-model.md)
for the full design.

### Admin access

A `/admin` area (site name/mailer identity, and the sent-email log with
resend) is gated by an **admin role read from your OIDC provider** -- not a
role stored only in this app. Default `openid email profile` OIDC scopes
never carry roles, so the app looks for a role list in a custom, namespaced
ID-token claim, whose name is set by `OIDC_ROLES_CLAIM` (default
`https://debt-relief-tracker.app/roles`). A user is granted admin access
whenever that claim's list includes the string `"admin"`; this is re-synced
from the token on every login, so revoking the role in your IdP takes effect
the next time that person logs in.

**Auth0 setup (step by step)**, since that's this deployment's IdP:

1. **Dashboard → User Management → Roles → Create Role.** Name it `admin`
   (this exact string is what the app checks for).
2. **Dashboard → User Management → Users** → open the user who should be an
   admin → **Roles** tab → **Assign Roles** → pick `admin`.
3. **Dashboard → Actions → Library → Build Custom** → trigger: **Login /
   Post Login**. Add:
   ```js
   exports.onExecutePostLogin = async (event, api) => {
     const claim = event.secrets.ROLES_CLAIM || 'https://debt-relief-tracker.app/roles';
     const roles = event.authorization?.roles || [];
     api.idToken.setCustomClaim(claim, roles);
   };
   ```
   (Add `ROLES_CLAIM` under the Action's **Secrets** if you changed
   `OIDC_ROLES_CLAIM` from the default, so the claim name always matches
   what the app expects.)
4. **Deploy** the Action, then **Actions → Flows → Login** → drag the new
   Action into the flow → **Apply**.
5. Log out and back in to the app; the claim now rides in the ID token and
   admin access is granted on that login.
6. **Dashboard → Applications → your app → Settings → Allowed Logout
   URLs** → add your deployment's root URL (e.g.
   `https://yourapp.example.com/`). Logging out of the app also ends your
   Auth0 session via Auth0's `/v2/logout` endpoint; without this URL
   allow-listed, Auth0 refuses that redirect and shows an error instead of
   sending you back to the app.

**Other OIDC providers** need the same three ingredients, configured in
whatever that provider calls its claims/token customization:

- **Okta**: Security → API → Authorization Servers → your server → **Claims**
  tab → Add Claim, with a Groups/Expression claim mapped into the ID token
  under your chosen claim name.
- **Keycloak**: Client → **Client Scopes** → add a **Mapper** of type "User
  Realm Role" (or "User Client Role"), set the **Token Claim Name** to your
  `OIDC_ROLES_CLAIM` value, and add it to the ID token.
- **Any other provider**: look for "custom claims", "claims mapping", or
  "token customization" in its docs -- the goal is always an ID-token claim,
  at the configured name, containing a list of role strings.

In local no-auth dev mode (no `OIDC_ISSUER`/`OIDC_CLIENT_ID`/
`OIDC_CLIENT_SECRET` set), `/admin` is reachable without any of this.

### Display names

Your IdP is the source of truth for display names: each login copies the ID
token's `name` claim onto your account. You can also edit your name under
**Settings → Your name**. What saving does depends on your setup:

- **Auth0 with Management API credentials** (below): email/password
  (database-connection) users' edits are written to Auth0 first and only then
  saved locally. Social-login users (Google, etc.) see their name read-only,
  because Auth0 re-syncs it from that provider on every login.
- **Any other OIDC provider, or Auth0 without those credentials**: the edit
  is saved in this app only, and from then on login no longer overwrites it.
- **No-auth mode**: saved locally.

**Auth0 Management API setup (optional):**

1. **Dashboard → Applications → Create Application** → **Machine to Machine**.
   Use a separate app, not your login app.
2. Authorize it for the **Auth0 Management API** with only the
   `update:users` permission.
3. Set `AUTH0_MGMT_CLIENT_ID` and `AUTH0_MGMT_CLIENT_SECRET` from that app.
   If `OIDC_ISSUER` is a custom domain, also set `AUTH0_MGMT_DOMAIN` to your
   canonical tenant URL (e.g. `https://your-tenant.us.auth0.com`), because
   the Management API isn't served on custom domains.

### Analytics (optional)

Set `PUBLIC_UMAMI_URL` (your Umami base URL, e.g. `https://umami.example.com`)
and `PUBLIC_UMAMI_ID` (the website ID) to add the
[Umami](https://umami.is) tracking script to every page. If either is unset,
no script is added.

## Requirements

- **PostgreSQL** (16 is what the compose file and CI use). It is the only supported database -- there is
  no embedded/SQLite mode. With Docker it runs as a small sidecar container
  (see [Deployment](#deployment-docker)); for local development any Postgres
  you already have will do.
- Elixir/OTP and Node.js for local development (see `Dockerfile` for the
  versions the image is built with). Docker users need neither.

## Local development

You need a running PostgreSQL. By default the app connects as user
`postgres` / password `postgres` on `localhost` and uses the databases
`debt_relief_tracker_dev` and `debt_relief_tracker_test` (see
`config/dev.exs` and `config/test.exs`). If your local Postgres is set up
differently, set `DATABASE_URL` instead:

```sh
export DATABASE_URL=ecto://myuser:mypassword@localhost/debt_relief_tracker_dev
```

No local Postgres? A throwaway one in Docker:

```sh
docker run -d --name drt-pg -p 127.0.0.1:5432:5432 \
  -e POSTGRES_PASSWORD=postgres postgres:16-alpine
```

* Run `mix setup` to install everything: Elixir deps, create and migrate the
  database, Tailwind/esbuild, and the JS packages under `assets/`
  (`npm install`)
* Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`

Now you can visit [`localhost:4123`](http://localhost:4123) from your browser.

## Tests

The suite runs against a real PostgreSQL (the same engine as production), so
you need one reachable with the settings above -- `mix test` creates and
migrates the `debt_relief_tracker_test` database itself:

```sh
mix test                         # the default suite
mix test --include browser       # + real-Chromium tests (see docs/holo-ui-conventions.md)
```

Point it at a different server with `DATABASE_URL`, e.g.
`DATABASE_URL=ecto://postgres:secret@db.internal/drt_test mix test`.
`MIX_TEST_PARTITION` is honoured, for running partitions side by side.

**No Postgres server handy but the Postgres binaries installed?**
`scripts/pg_test.sh` starts a throwaway cluster in a temp directory (loopback
only, deleted on exit) and runs the tests against it:

```sh
scripts/pg_test.sh                          # mix test
scripts/pg_test.sh test --include browser   # browser tests
scripts/pg_test.sh migrate-check            # migrate up, roll back the reversible tail, migrate up
```

**CI.** `.github/workflows/ci.yml` runs formatting, a warnings-as-errors
compile, the test suite and a migration up/down/up check against a
`postgres:16` service container, and smoke-tests the Docker image with
`docker compose`. To run the tests in your own CI, give the job a Postgres
service reachable as `postgres`/`postgres` on `localhost:5432` (or set
`DATABASE_URL`):

```yaml
services:
  postgres:
    image: postgres:16
    env: { POSTGRES_USER: postgres, POSTGRES_PASSWORD: postgres }
    ports: ["5432:5432"]
    options: >-
      --health-cmd "pg_isready -U postgres" --health-interval 5s
      --health-timeout 5s --health-retries 10
```

## Deployment (Docker)

The app ships as a single Docker image, and `docker-compose.yml` runs it
together with a PostgreSQL **sidecar container**, so you don't install or
manage a database yourself:

```sh
cp .env.example .env
# edit .env and fill in the required values:
#   SECRET_KEY_BASE   mix phx.gen.secret   (or: openssl rand -base64 64)
#   ENCRYPTION_KEY    see "Field encryption" below -- back it up!
#   POSTGRES_PASSWORD openssl rand -hex 24
#   RESEND_API_KEY / MAILER_FROM_EMAIL   see "Email" below
docker compose up -d --build
```

Then open <http://localhost:4123>. The compose file in this repo is
the reference setup:

```yaml
services:
  app:
    build: .
    env_file: .env
    ports:
      - "${PORT:-4123}:4123"
    environment:
      PHX_HOST: "${PHX_HOST:-localhost}"
      PORT: "4123"
      SECRET_KEY_BASE: "${SECRET_KEY_BASE:?set SECRET_KEY_BASE in .env}"
      ENCRYPTION_KEY: "${ENCRYPTION_KEY:?set ENCRYPTION_KEY in .env}"
      RESEND_API_KEY: "${RESEND_API_KEY:?set RESEND_API_KEY in .env}"
      MAILER_FROM_EMAIL: "${MAILER_FROM_EMAIL:?set MAILER_FROM_EMAIL in .env}"
      # `postgres` is the service name below.
      DATABASE_URL: "ecto://debt_relief_tracker:${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD in .env}@postgres/debt_relief_tracker"
      DATABASE_USE_SSL: "false"   # plain TCP on the private compose network
    depends_on:
      postgres:
        condition: service_healthy
    restart: unless-stopped

  postgres:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: debt_relief_tracker
      POSTGRES_USER: debt_relief_tracker
      POSTGRES_PASSWORD: "${POSTGRES_PASSWORD:?set POSTGRES_PASSWORD in .env}"
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U debt_relief_tracker -d debt_relief_tracker"]
      interval: 5s
      timeout: 5s
      retries: 10
    restart: unless-stopped

volumes:
  postgres_data:
```

Things worth knowing:

- **Your data lives in the `postgres_data` named volume**, not in the app
  container. `docker compose down` keeps it; `docker compose down -v`
  **deletes it**.
- Postgres is **not published to the host** -- only the app can reach it, over
  the compose network. To inspect it, use
  `docker compose exec postgres psql -U debt_relief_tracker`.
- The app applies database migrations automatically on start-up.
- `POSTGRES_PASSWORD` is baked into `DATABASE_URL`, so use a password without
  URL-special characters (`openssl rand -hex 24` is a good choice), or
  percent-encode it.
- `POSTGRES_PASSWORD` only takes effect when the volume is first created;
  changing it later in `.env` does not change the database's password.
- Everything else in `.env` (OIDC, `E2EE`, `FORCE_SSL`, ...) is passed to the
  app via `env_file`; `.env.example` documents every variable.

**Already have a Postgres?** (managed, or one shared with other apps)
Drop the `postgres` service and the `depends_on`, and set `DATABASE_URL`
yourself. SSL to the database is on by default in production; add
`DATABASE_USE_SSL=false` only if the server doesn't speak TLS:

```yaml
services:
  app:
    build: .
    env_file: .env
    ports: ["4123:4123"]
    environment:
      DATABASE_URL: "ecto://user:password@db.example.com/debt_relief_tracker"
      # ...plus the same SECRET_KEY_BASE / ENCRYPTION_KEY / RESEND_* as above
```

### Backups

Everything is in Postgres, so back it up with `pg_dump`:

```sh
# back up
docker compose exec -T postgres pg_dump -U debt_relief_tracker -Fc debt_relief_tracker > backup.dump

# restore into a fresh, empty database (stop the app first)
docker compose stop app
docker compose exec -T postgres pg_restore -U debt_relief_tracker -d debt_relief_tracker --clean --if-exists < backup.dump
docker compose start app
```

A backup is only useful together with your `ENCRYPTION_KEY` (see
[Field encryption](#field-encryption)) -- keep both.

### Upgrading from SQLite

Earlier versions defaulted to a SQLite file (`DATABASE_PATH`,
`/data/debt_tracker.db`). **SQLite is no longer supported**, and there is no
automatic import: `DATABASE_PATH` and the `./data` bind mount are ignored.
The old `docker-compose.postgres.yml` overlay is gone too -- its Postgres
service is now part of `docker-compose.yml`. If you have data in an old
SQLite file you want to keep, run the previous version of the app against it,
export your debts and payments (CSV export in the app), and re-enter or
import them into the new Postgres-backed install. Your old `.db` file is never
modified or deleted.

See [`docs/architecture/0008-postgres-only.md`](docs/architecture/0008-postgres-only.md)
for the reasoning and [`docs/architecture/0003-self-hosting-and-docker.md`](docs/architecture/0003-self-hosting-and-docker.md)
for how the image is built.

## Email

Transactional email (workspace invites/share notices, and a welcome email on
signup) is sent via [Resend](https://resend.com) through Swoosh. In
dev/test, mail is captured locally and never actually sent -- no Resend
account needed (view it at `/dev/mailbox` in dev).

**In production, Resend is required.** `RESEND_API_KEY` and
`MAILER_FROM_EMAIL` must be set or the app fails to boot; `MAILER_FROM_NAME`
is optional. See `.env.example` and `config/runtime.exs` for details. The
site name, from name/email, and whether the welcome email sends at all can
all be overridden from `/admin` without redeploying, which also has a log of
every email sent with a resend action.

## Field encryption

Sensitive financial fields (balances, APRs, payment amounts, debt/lender
names, retirement figures) are encrypted at rest -- see
[`docs/architecture/0005-field-level-encryption.md`](docs/architecture/0005-field-level-encryption.md).

**In production, `ENCRYPTION_KEY` is required** or the app fails to boot.
Generate one with:

```sh
elixir -e ':crypto.strong_rand_bytes(32) |> Base.encode64() |> IO.puts()'
```

**Back this up somewhere durable (e.g. a password manager) before
deploying.** If it is ever lost, every encrypted column becomes
permanently unreadable -- database backups will not help, since they
contain the same ciphertext. Dev/test use a fixed dummy key checked into
`config/dev.exs`/`config/test.exs`; no setup needed locally.
