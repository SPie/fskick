defmodule Fskick.Schnipo.Events.SchnipoEntryDeleted do
  @moduledoc """
  A year's Schnipo entry was deleted, together with its winners. The year can
  be recorded again afterwards. `deleted_by` is the id of the deleting user,
  for the audit trail only.
  """

  @derive Jason.Encoder
  defstruct [:year, :deleted_by]
end
