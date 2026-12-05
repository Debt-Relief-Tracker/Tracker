defmodule DebtReliefTracker.Repo do
  @moduledoc """
  The application's Ecto repo. PostgreSQL is the only supported database
  (docs/architecture/0008-postgres-only.md); the connection is configured
  from `DATABASE_URL` in `config/runtime.exs`.
  """

  use Ecto.Repo,
    otp_app: :debt_relief_tracker,
    adapter: Ecto.Adapters.Postgres
end
