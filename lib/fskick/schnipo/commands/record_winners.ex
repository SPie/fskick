defmodule Fskick.Schnipo.Commands.RecordWinners do
  @moduledoc """
  Command to record the winners of one year's Schnipo tournament.

  Structural validation lives here: the date and at least one player are
  required, a player appears only once, and the year (taken from the date)
  has no entry in the read model yet. Whether the players exist is checked
  by `Fskick.Schnipo.WinnersForm` before the command is built.

  The aggregate is identified by `year`, so the event store itself rejects a
  second entry for a year even when two submissions race past the read-model
  check.

  `created_by` is the id of the user who entered the winners, set by the
  context from the current user and never taken from form input.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Fskick.Repo
  alias Fskick.Schnipo.Winners

  @primary_key false
  embedded_schema do
    field :year, :integer
    field :won_on, :date
    field :player_ids, {:array, :binary_id}
    field :created_by, :binary_id
  end

  @doc """
  Build a validated `%RecordWinners{}` from raw attrs. The year is derived
  from `won_on`.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:won_on, :player_ids, :created_by])
    |> validate_required([:won_on])
    |> validate_players()
    |> put_year()
    |> validate_year_available()
    |> apply_action(:insert)
  end

  defp validate_players(changeset) do
    case get_field(changeset, :player_ids) do
      ids when ids in [nil, []] ->
        add_error(changeset, :player_ids, "needs at least one player")

      ids ->
        if length(Enum.uniq(ids)) == length(ids),
          do: changeset,
          else: add_error(changeset, :player_ids, "contains duplicate players")
    end
  end

  defp put_year(changeset) do
    case get_field(changeset, :won_on) do
      nil -> changeset
      date -> put_change(changeset, :year, date.year)
    end
  end

  defp validate_year_available(changeset) do
    case get_field(changeset, :year) do
      nil ->
        changeset

      year ->
        if Repo.exists?(from e in Winners, where: e.year == ^year),
          do: add_error(changeset, :won_on, "year already has a winner entry"),
          else: changeset
    end
  end
end
