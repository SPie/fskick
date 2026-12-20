defmodule Fskick.Games.Events.GameRescheduled do
  @moduledoc """
  The kickoff time (`played_at`) of a game was changed. `changed_by` is the
  id of the editing user, for the audit trail only.
  """

  @derive Jason.Encoder
  defstruct [:game_id, :played_at, :changed_by]
end
