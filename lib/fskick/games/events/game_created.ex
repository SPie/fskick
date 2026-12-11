defmodule Fskick.Games.Events.GameCreated do
  @moduledoc """
  A game was recorded.

  `created_by` is the id of the user who entered the game, kept for the
  audit trail only (nothing projects it). It is `nil` for games recorded
  without an acting user (the mix task, the legacy migration) and for
  every event stored before the field existed.
  """

  @derive Jason.Encoder
  defstruct [
    :game_id,
    :season_id,
    :played_at,
    :team_a,
    :team_b,
    :outcome,
    :created_by
  ]
end
