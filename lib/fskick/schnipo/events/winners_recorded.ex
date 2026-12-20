defmodule Fskick.Schnipo.Events.WinnersRecorded do
  @moduledoc """
  The winners of a year's Schnipo tournament were recorded.

  `created_by` is the id of the user who entered them, kept for the audit
  trail only (nothing projects it).
  """

  @derive Jason.Encoder
  defstruct [:year, :won_on, :player_ids, :created_by]
end
