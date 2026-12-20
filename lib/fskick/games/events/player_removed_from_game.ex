defmodule Fskick.Games.Events.PlayerRemovedFromGame do
  @moduledoc """
  A player was removed from a team of a game. `team` (`"team_a" | "team_b"`)
  names the team they were removed from, so projectors delete only that
  membership: a player moved to the other team is removed from one team and
  added to the other, in either order. `changed_by` is the id of the editing
  user, for the audit trail only.
  """

  @derive Jason.Encoder
  defstruct [:game_id, :player_id, :team, :changed_by]
end
