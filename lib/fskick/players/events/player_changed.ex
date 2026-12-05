defmodule Fskick.Players.Events.PlayerChanged do
  @moduledoc """
  A user edited a player's data on the player edit page.

  Kept apart from `Fskick.Players.Events.PlayerRenamed` (the self-service rename
  from profile editing) for the audit trail: `changed_by` is the id of the
  user who made the change, which need not be the player's own user.
  """

  @derive Jason.Encoder
  defstruct [:player_id, :name, :changed_by]
end
