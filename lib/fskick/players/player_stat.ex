defmodule Fskick.Players.PlayerStat do
  @moduledoc """
  Derived player ranking row returned by `Fskick.Players.list_player_stats/1`.

  Not persisted: built at read time from the aggregated
  `Fskick.Games.PlayerResult` rows (raw `wins` and `games` counters) plus
  derivations (`points`, `win_ratio`,
  `games_ratio`) and rank (`position`).
  """

  defstruct [
    :position,
    :player_id,
    :name,
    :wins,
    :games,
    :points,
    :win_ratio,
    :games_ratio
  ]
end
