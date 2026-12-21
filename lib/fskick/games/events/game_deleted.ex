defmodule Fskick.Games.Events.GameDeleted do
  @moduledoc """
  A game was deleted, together with its roster. `deleted_by` is the id of the
  deleting user, for the audit trail only.
  """

  @derive Jason.Encoder
  defstruct [:game_id, :deleted_by]
end
