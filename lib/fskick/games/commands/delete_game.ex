defmodule Fskick.Games.Commands.DeleteGame do
  @moduledoc """
  Command to delete an existing game. There is no input to validate: it is
  built from the game's id (`new/2`), never cast from form params. Whether
  the game exists is up to `Fskick.Games.Aggregates.Game`.

  `deleted_by` is the id of the deleting user, set by the context and never
  taken from form input.
  """

  use Ecto.Schema

  @primary_key false
  embedded_schema do
    field :game_id, :binary_id
    field :deleted_by, :binary_id
  end

  @doc "Build a `%DeleteGame{}` for the game `game_id`, issued by the user `deleted_by`."
  def new(game_id, deleted_by \\ nil) do
    {:ok, %__MODULE__{game_id: game_id, deleted_by: deleted_by}}
  end
end
