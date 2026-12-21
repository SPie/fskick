defmodule Fskick.Schnipo.Events.WinnerRemoved do
  @moduledoc """
  A player was removed from the winners of a year's Schnipo tournament.
  `changed_by` is the id of the editing user, for the audit trail only.
  """

  @derive Jason.Encoder
  defstruct [:year, :player_id, :changed_by]
end
