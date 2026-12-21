defmodule Fskick.Games.Commands.DeleteGame do
  @moduledoc """
  Command to delete an existing game. Nothing needs validating beyond what
  the context already knows: it is built from the read-model game (`new/2`),
  so `game_id` is never cast from input. Whether the game still exists is up
  to `Fskick.Games.Aggregates.Game`.

  `deleted_by` is the id of the deleting user, set by the context and never
  taken from form input.
  """

  use Ecto.Schema

  alias Fskick.Games.Game

  @primary_key false
  embedded_schema do
    field :game_id, :binary_id
    field :deleted_by, :binary_id
  end

  @doc "Build a `%DeleteGame{}` for `game`, issued by the user `deleted_by`."
  def new(%Game{} = game, deleted_by \\ nil) do
    {:ok, %__MODULE__{game_id: game.id, deleted_by: deleted_by}}
  end
end
