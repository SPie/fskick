defmodule Fskick.Schnipo.Commands.DeleteSchnipoEntry do
  @moduledoc """
  Command to delete an existing year's Schnipo entry. It is built from the
  read-model entry (`new/2`), so `year` is never cast from input. Whether the
  entry still exists is up to `Fskick.Schnipo.Aggregates.Winners`.

  `deleted_by` is the id of the deleting user, set by the context and never
  taken from form input.
  """

  use Ecto.Schema

  alias Fskick.Schnipo.Winners

  @primary_key false
  embedded_schema do
    field :year, :integer
    field :deleted_by, :binary_id
  end

  @doc "Build a `%DeleteSchnipoEntry{}` for `entry`, issued by the user `deleted_by`."
  def new(%Winners{} = entry, deleted_by \\ nil) do
    {:ok, %__MODULE__{year: entry.year, deleted_by: deleted_by}}
  end
end
