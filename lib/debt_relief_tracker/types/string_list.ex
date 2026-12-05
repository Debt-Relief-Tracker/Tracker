defmodule DebtReliefTracker.Types.StringList do
  @moduledoc """
  Stores a list of strings as a JSON-encoded text column, e.g.
  `ApiToken.scopes`. Not `{:array, :string}`: the column was created as text
  back when the app supported two databases (ADR 0001, superseded by ADR 0008),
  and existing deployments store JSON-encoded strings there, so the format
  must not change.
  """

  use Ecto.Type

  def type, do: :string

  def cast(value) when is_list(value) do
    if Enum.all?(value, &is_binary/1) do
      {:ok, value}
    else
      :error
    end
  end

  def cast(_), do: :error

  def load(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, list} when is_list(list) -> {:ok, list}
      _ -> :error
    end
  end

  def dump(value) when is_list(value), do: Jason.encode(value)
  def dump(_), do: :error
end
