defmodule Fskick.Schnipo.Events.WinnersRescheduled do
  @moduledoc """
  The date a year's Schnipo tournament was won on was changed (within the
  same year). `changed_by` is the id of the editing user, for the audit trail
  only.
  """

  @derive Jason.Encoder
  defstruct [:year, :won_on, :changed_by]
end
