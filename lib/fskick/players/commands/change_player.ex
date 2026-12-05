defmodule Fskick.Players.Commands.ChangePlayer do
  @moduledoc """
  Command to change a player's data from the player edit page, on behalf of
  the user in `changed_by`.

  Structural validation lives here; the name rules are shared through
  `Fskick.Players.PlayerName`, which ignores the player's own row when checking
  availability. State-dependent invariants (the player must exist) live in the
  aggregate.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Players.PlayerName

  @primary_key false
  embedded_schema do
    field :player_id, :binary_id
    field :name, :string
    field :changed_by, :binary_id
  end

  @doc """
  Build a validated `%ChangePlayer{}` from raw attrs.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:player_id, :name, :changed_by])
    |> validate_required([:player_id, :changed_by])
    |> PlayerName.validate()
    |> apply_action(:insert)
  end
end
