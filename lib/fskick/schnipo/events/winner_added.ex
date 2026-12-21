defmodule Fskick.Schnipo.Events.WinnerAdded do
  @moduledoc """
  A player was added to the winners of a year's Schnipo tournament after the
  entry was recorded. `changed_by` is the id of the editing user, for the
  audit trail only.
  """

  @derive Jason.Encoder
  defstruct [:year, :player_id, :changed_by]
end
