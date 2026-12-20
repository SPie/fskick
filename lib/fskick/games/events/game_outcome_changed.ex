defmodule Fskick.Games.Events.GameOutcomeChanged do
  @moduledoc """
  The outcome of a game was changed. `outcome` is the new outcome
  (`"team_a_won" | "team_b_won" | "draw"`), a string like in `GameCreated`.
  `changed_by` is the id of the editing user, for the audit trail only.

  Deliberately carries no roster or old outcome: projectors update the
  game's rows by `game_id` and team.
  """

  @derive Jason.Encoder
  defstruct [:game_id, :outcome, :changed_by]
end
