defmodule Fskick.Schnipo.Commands.ChangeSchnipoEntry do
  @moduledoc """
  Command to change an existing year's Schnipo entry: the date it was won on
  and its winners. `player_ids` is the **complete** target list of winners;
  the aggregate works out who was removed or added, and whether the date
  changed at all — so the command may change only the date, only the winners,
  or both.

  The year is fixed (it identifies the aggregate): the command is built from
  the read-model entry (`new/3`), so `year` is never cast from input, and the
  new date must lie in that year. Structural validation lives here and shares
  the winner rules of `Fskick.Schnipo.WinnerRules` with `RecordWinners`.
  Whether the entry exists, and which events the change calls for, is up to
  `Fskick.Schnipo.Aggregates.Winners`.

  `changed_by` is the id of the editing user, set by the context and never
  taken from form input.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Schnipo.WinnerRules
  alias Fskick.Schnipo.Winners

  @primary_key false
  embedded_schema do
    field :year, :integer
    field :won_on, :date
    field :player_ids, {:array, :binary_id}
    field :changed_by, :binary_id
  end

  @doc """
  Build a validated `%ChangeSchnipoEntry{}` for `entry` from raw attrs,
  issued on behalf of the user `changed_by` (set here, never cast).

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(%Winners{} = entry, attrs, changed_by \\ nil) do
    %__MODULE__{year: entry.year, changed_by: changed_by}
    |> cast(attrs, [:won_on, :player_ids])
    |> validate_required([:won_on])
    |> WinnerRules.validate()
    |> validate_in_year()
    |> apply_action(:update)
  end

  defp validate_in_year(changeset) do
    year = get_field(changeset, :year)

    validate_change(changeset, :won_on, fn :won_on, date ->
      if date.year == year, do: [], else: [won_on: "must be in #{year}"]
    end)
  end
end
