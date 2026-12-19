defmodule Fskick.Schnipo do
  @moduledoc """
  The yearly Schnipo tournament: a record of each year's winners.

  This is deliberately separate from games — nothing here touches
  `player_results`, standings or streaks. Winners are entered through
  `Fskick.Schnipo.WinnersForm` and recorded once per year; there is no edit
  or delete.
  """

  import Ecto.Query, only: [from: 2]

  alias Fskick.App
  alias Fskick.CQRS.Projection
  alias Fskick.Players.Player
  alias Fskick.Repo
  alias Fskick.Schnipo.Winners
  alias Fskick.Schnipo.WinnersForm
  alias Fskick.Users.Scope

  @doc "The winners form without validation, for the initial render."
  def change_new_winners(attrs \\ %{}), do: WinnersForm.changeset(attrs)

  @doc """
  The winners form with the errors a submission would get, marked for
  display. Dispatches nothing.
  """
  def validate_new_winners(attrs, today \\ Date.utc_today()) do
    WinnersForm.validate(attrs, today)
  end

  @doc """
  Record a year's winners on behalf of the user in `scope`, who is stored as
  `created_by` on `WinnersRecorded`.

  `attrs` are the `Fskick.Schnipo.WinnersForm` params: `won_on` (a date,
  today or earlier) and `player_ids` (a non-empty list of player ids).

  Returns `{:ok, %Winners{}}` once the entry is projected, or:
  - `{:error, %Ecto.Changeset{}}` when the input is invalid, including a year
    that already has an entry
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for other dispatch failures
  """
  def record_winners(%Scope{user: %{id: created_by}}, attrs, today \\ Date.utc_today()) do
    with {:ok, command} <- WinnersForm.command(attrs, created_by, today),
         :ok <- dispatch(command, attrs) do
      Projection.await(Winners, command.year)
    end
  end

  # A projection that lags behind the event store passes the read-model
  # check, and the aggregate then reports the year as taken.
  defp dispatch(command, attrs) do
    case App.dispatch(command) do
      {:error, :already_created} ->
        changeset =
          attrs
          |> WinnersForm.changeset()
          |> Ecto.Changeset.add_error(:won_on, "year already has a winner entry")

        {:error, %{changeset | action: :insert}}

      other ->
        other
    end
  end

  @doc """
  Returns every year's entry, newest year first, each with its `:players`
  (sorted by name) resolved from the read model.
  """
  def list_winners() do
    winners = Repo.all(from e in Winners, order_by: [desc: e.year])
    ids = winners |> Enum.flat_map(& &1.player_ids) |> Enum.uniq()

    players =
      Repo.all(from p in Player, where: p.id in ^ids, order_by: [asc: p.name])
      |> Map.new(&{&1.id, &1})

    Enum.map(winners, fn entry ->
      sorted =
        entry.player_ids
        |> Enum.flat_map(&List.wrap(players[&1]))
        |> Enum.sort_by(& &1.name)

      %{entry | players: sorted}
    end)
  end
end
