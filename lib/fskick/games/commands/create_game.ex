defmodule Fskick.Games.Commands.CreateGame do
  @moduledoc """
  Command to record a new game.

  A game has two team slots (`team_a`, `team_b`) but one slot may be
  empty — used to record outcomes where only one side is present.
  At least one team must contain a player. When a team is empty the
  populated team cannot be the winner — only outcomes that the empty
  team "wins" or `:draw` are valid:

  - team_b empty: outcome may be `:draw` (everyone played, no winning
    side) or `:team_b_won` (the populated team lost).
  - team_a empty: symmetric — `:draw` or `:team_a_won`.

  Structural validation lives here: presence of all fields, a valid
  outcome and the roster rules of `Fskick.Games.RosterRules` (at least
  one player total, no duplicates, the empty-team outcome constraint). Player and
  season existence is checked at the context layer (read-model
  lookups) before the command is built.

  `created_by` is the id of the user who entered the game, set by the
  context from the current user and never taken from form input. It is
  optional: games recorded by the mix task or the legacy migration have
  no acting user.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Games.RosterRules

  @outcomes [:team_a_won, :team_b_won, :draw]

  @primary_key false
  embedded_schema do
    field :game_id, :binary_id
    field :season_id, :binary_id
    field :played_at, :utc_datetime_usec
    field :team_a, {:array, :binary_id}
    field :team_b, {:array, :binary_id}
    field :outcome, Ecto.Enum, values: @outcomes
    field :created_by, :binary_id
  end

  @doc """
  Build a validated `%CreateGame{}` from raw attrs.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:game_id, :season_id, :played_at, :team_a, :team_b, :outcome, :created_by])
    |> validate_required([:game_id, :season_id, :played_at, :team_a, :team_b, :outcome])
    |> RosterRules.validate()
    |> apply_action(:insert)
  end
end
