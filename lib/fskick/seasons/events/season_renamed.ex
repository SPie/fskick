defmodule Fskick.Seasons.Events.SeasonRenamed do
  @derive Jason.Encoder
  defstruct [:season_id, :name]
end
