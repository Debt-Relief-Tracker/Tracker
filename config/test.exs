import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
#
# Needs a running PostgreSQL. These defaults match the CI service container;
# set DATABASE_URL to use a different server (see config/runtime.exs), or run
# scripts/pg_test.sh for a throwaway local cluster.
config :debt_relief_tracker, DebtReliefTracker.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "debt_relief_tracker_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool_size: 10,
  pool: Ecto.Adapters.SQL.Sandbox

# Test-only encryption key -- fixed and checked in on purpose, same as
# secret_key_base below. Production reads ENCRYPTION_KEY (config/runtime.exs).
config :debt_relief_tracker, DebtReliefTracker.Vault,
  key: "sHJ+juI57HmKhndlYsctL10faW2FtR8MPvRgu5jtmbE="

# DebtReliefTracker.Boot writes to the database at application start, which
# would fail under the Sandbox's :manual mode before any test has checked out
# a connection -- tests seed their own fixtures instead.
config :debt_relief_tracker, :run_boot_tasks, false

# Same reason as :run_boot_tasks above -- DuePayments.Scheduler's first
# check would otherwise touch the database before the sandbox connection is
# checked out. Tests call DuePayments.Scheduler.run_due_checks/0 directly
# instead of relying on the timer.
config :debt_relief_tracker, :run_scheduler, false

# Auth0Management's HTTP calls are stubbed per-test with Req.Test.
config :debt_relief_tracker, :auth0_req_options,
  plug: {Req.Test, DebtReliefTrackerWeb.Auth0Management}

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :debt_relief_tracker, DebtReliefTrackerWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "HGSZ25JeWJcHnUHU4mFtI2xnbyu9SHc1xq35zkF38ASVoT3SduyG8LKlVGGtghcu",
  # Browser tests (test/support/browser_case.ex) serve the endpoint on a random
  # loopback port, so the LiveView websocket's origin never matches `url`.
  check_origin: false,
  server: false

# In test we don't send emails
config :debt_relief_tracker, DebtReliefTracker.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true
