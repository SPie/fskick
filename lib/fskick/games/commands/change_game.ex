defmodule Fskick.Games.Commands.ChangeGame do
  @moduledoc """
  Command to change an existing game: its outcome, its kickoff time and
  its rosters. `team_a` and `team_b` are the **complete** target rosters;
  the aggregate works out who was removed, added or moved.

  The command is built from the read-model game (`new/2`), so `game_id` is
  never cast from input. Structural validation lives here and shares the
  roster rules of `Fskick.Games.RosterRules` with `CreateGame`. Whether the
  game exists, and which events the change calls for, is up to
  `Fskick.Games.Aggregates.Game`.

  `changed_by` is the id of the editing user, set by the context and never
  taken from form input.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Games.Game
  alias Fskick.Games.RosterRules

  @outcomes [:team_a_won, :team_b_won, :draw]

  @primary_key false
  embedded_schema do
    field :game_id, :binary_id
    field :played_at, :utc_datetime_usec
    field :team_a, {:array, :binary_id}
    field :team_b, {:array, :binary_id}
    field :outcome, Ecto.Enum, values: @outcomes
    field :changed_by, :binary_id
  end

  @doc """
  Build a validated `%ChangeGame{}` for `game` from raw attrs, issued on
  behalf of the user `changed_by` (set here, never cast).

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(%Game{} = game, attrs, changed_by \\ nil) do
    %__MODULE__{game_id: game.id, changed_by: changed_by}
    |> cast(attrs, [:played_at, :team_a, :team_b, :outcome])
    |> validate_required([:played_at, :team_a, :team_b, :outcome])
    |> RosterRules.validate()
    |> apply_action(:update)
  end
end
