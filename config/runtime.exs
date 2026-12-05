import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/debt_relief_tracker start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :debt_relief_tracker, DebtReliefTrackerWeb.Endpoint, server: true
end

# PostgreSQL is the only supported database (docs/architecture/0008-postgres-only.md).
# DATABASE_URL (ecto://USER:PASS@HOST/DATABASE) is required in production. In
# dev/test it is optional and overrides the localhost defaults in config/dev.exs
# and config/test.exs.
database_url = System.get_env("DATABASE_URL") |> then(&if(&1 in [nil, ""], do: nil, else: &1))

if database_url do
  # SSL is on by default in production (managed Postgres such as Render's
  # requires it) and off elsewhere. DATABASE_USE_SSL=false/0 turns it off for
  # a plain-TCP sidecar Postgres (docker-compose.yml); true/1 turns it on.
  default_ssl = if config_env() == :prod, do: "true", else: "false"
  use_ssl = System.get_env("DATABASE_USE_SSL", default_ssl) not in ["false", "0"]

  config :debt_relief_tracker, DebtReliefTracker.Repo,
    url: database_url,
    ssl: use_ssl,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10")

  # The Sandbox pool is test-only.
  if config_env() == :test do
    config :debt_relief_tracker, DebtReliefTracker.Repo,
      pool: Ecto.Adapters.SQL.Sandbox,
      pool_size: 10
  end
end

if config_env() == :prod and is_nil(database_url) do
  raise """
  environment variable DATABASE_URL is missing.
  PostgreSQL is required. For example:

      DATABASE_URL=ecto://USER:PASSWORD@HOST/DATABASE

  See the README's Docker section for a docker-compose.yml that runs Postgres
  as a sidecar container.
  """
end

# See docs/architecture/0002-auth-and-sharing-model.md: OIDC is entirely
# optional. All three vars must be set together to enable it; otherwise the
# app runs with no login wall (DebtReliefTrackerWeb.OIDC.enabled?/0 is the
# single gate everything else checks).
oidc_issuer = System.get_env("OIDC_ISSUER")
oidc_client_id = System.get_env("OIDC_CLIENT_ID")
oidc_client_secret = System.get_env("OIDC_CLIENT_SECRET")

if oidc_issuer && oidc_client_id && oidc_client_secret do
  config :debt_relief_tracker, :oidc,
    issuer: oidc_issuer,
    client_id: oidc_client_id,
    client_secret: oidc_client_secret,
    # The claim admin access is read from (README's "Admin access" section) --
    # default OIDC scopes never carry roles, so the IdP must be configured to
    # add this custom claim to the ID token.
    roles_claim: System.get_env("OIDC_ROLES_CLAIM") || "https://debt-relief-tracker.app/roles"

  # Optional Auth0 Management API write-back for display names
  # (DebtReliefTrackerWeb.Auth0Management). A separate M2M app, not the login
  # client above. AUTH0_MGMT_DOMAIN is only needed when OIDC_ISSUER is a
  # custom domain -- the Management API lives on the canonical tenant domain.
  auth0_mgmt_client_id = System.get_env("AUTH0_MGMT_CLIENT_ID")
  auth0_mgmt_client_secret = System.get_env("AUTH0_MGMT_CLIENT_SECRET")

  if auth0_mgmt_client_id && auth0_mgmt_client_secret do
    config :debt_relief_tracker, :auth0_management,
      client_id: auth0_mgmt_client_id,
      client_secret: auth0_mgmt_client_secret,
      domain: System.get_env("AUTH0_MGMT_DOMAIN") || oidc_issuer
  else
    config :debt_relief_tracker, :auth0_management, nil
  end
else
  config :debt_relief_tracker, :oidc, nil
  config :debt_relief_tracker, :auth0_management, nil
end

# End-to-end encrypted mode (docs/architecture/0007-e2ee.md). Read once here;
# DebtReliefTracker.E2EE.enabled?/0 is the single gate. "true"/"1"/"yes" in any
# case turns it on, anything else (or unset) leaves it off. IRREVERSIBLE in v1.
# (Same rule as DebtReliefTracker.E2EE.parse_flag/1; config cannot call app code.)
e2ee_flag = (System.get_env("E2EE") || "") |> String.trim() |> String.downcase()
config :debt_relief_tracker, :e2ee, e2ee_flag in ~w(true 1 yes)

# Optional Umami analytics (root.html.heex). Both vars must be set together;
# they're read at runtime so the host and website ID stay out of the repo.
# PUBLIC_UMAMI_URL is the Umami base URL -- /script.js is appended.
umami_url = System.get_env("PUBLIC_UMAMI_URL")
umami_id = System.get_env("PUBLIC_UMAMI_ID")

if umami_url && umami_id do
  config :debt_relief_tracker, :umami,
    script_url: String.trim_trailing(umami_url, "/") <> "/script.js",
    website_id: umami_id
else
  config :debt_relief_tracker, :umami, nil
end

# Opt-in TLS hardening (HTTP->HTTPS redirect honouring x-forwarded-proto, HSTS,
# Secure cookies). Default off so plain-HTTP self-hosting keeps working.
config :debt_relief_tracker,
       :force_ssl,
       String.downcase(System.get_env("FORCE_SSL") || "") in ["true", "1", "yes"]

if config_env() == :prod do
  # Lets E2EE.check_boot treat an unset PHX_HOST as public (not local).
  config :debt_relief_tracker, :prod_release, true

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"
  port = String.to_integer(System.get_env("PORT") || "4123")

  config :debt_relief_tracker, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :debt_relief_tracker, DebtReliefTrackerWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :debt_relief_tracker, DebtReliefTrackerWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :debt_relief_tracker, DebtReliefTrackerWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # Transactional email (workspace-share notifications and invitations) is
  # sent via Resend. Unlike OIDC, this isn't an optional integration -- once
  # configured, a missing key means invite emails silently vanish with no
  # operator signal, so fail fast at boot instead (same style as
  # SECRET_KEY_BASE above).
  resend_api_key =
    System.get_env("RESEND_API_KEY") ||
      raise """
      environment variable RESEND_API_KEY is missing.
      Get an API key from https://resend.com/api-keys
      """

  config :debt_relief_tracker, DebtReliefTracker.Mailer,
    adapter: Swoosh.Adapters.Resend,
    api_key: resend_api_key

  mailer_from_email =
    System.get_env("MAILER_FROM_EMAIL") ||
      raise """
      environment variable MAILER_FROM_EMAIL is missing.
      This must be an address on a domain verified with Resend.
      """

  config :debt_relief_tracker, :mailer,
    from: {System.get_env("MAILER_FROM_NAME") || "Debt Relief Tracker", mailer_from_email}

  # Encrypts the financial fields in the database (see
  # docs/architecture/0005-field-level-encryption.md) -- 32 random bytes,
  # base64-encoded. Losing this key permanently destroys the encrypted data;
  # database backups will not help.
  encryption_key =
    System.get_env("ENCRYPTION_KEY") ||
      raise """
      environment variable ENCRYPTION_KEY is missing.
      Generate one with:

          elixir -e ':crypto.strong_rand_bytes(32) |> Base.encode64() |> IO.puts()'

      Store it somewhere durable (e.g. a password manager) before deploying --
      if it is ever lost, every encrypted column becomes permanently
      unreadable.
      """

  config :debt_relief_tracker, DebtReliefTracker.Vault, key: encryption_key
end
