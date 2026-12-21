defmodule Fskick.Schnipo do
  @moduledoc """
  The yearly Schnipo tournament: a record of each year's winners.

  This is deliberately separate from games — nothing here touches
  `player_results`, standings or streaks. Winners are entered through
  `Fskick.Schnipo.WinnersForm` and recorded once per year; an entry's date
  (within its year) and winners can be changed afterwards, and an
  entry can be deleted.
  """

  import Ecto.Query, only: [from: 2]

  alias Fskick.App
  alias Fskick.CQRS.Projection
  alias Fskick.Players.Player
  alias Fskick.Repo
  alias Fskick.Schnipo.Commands.ChangeSchnipoEntry
  alias Fskick.Schnipo.Commands.DeleteSchnipoEntry
  alias Fskick.Schnipo.WinnerPlayer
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
  Returns the entry of `year` with its `:players` preloaded as
  `list_winners/0` does, or `nil` when there is no such entry. `year` may be
  an integer or a string.
  """
  def get_winners_for_edit(year) do
    with {year, ""} <- parse_year(year),
         %Winners{} = entry <- Repo.get(Winners, year) do
      Repo.preload(entry, players: from(p in Player, order_by: p.name))
    else
      _ -> nil
    end
  end

  defp parse_year(year) when is_integer(year), do: {year, ""}
  defp parse_year(year) when is_binary(year), do: Integer.parse(year)

  @doc """
  The winners form for editing `entry` without validation, for the initial
  render: the entry's current date and winners.
  """
  def change_winners(%Winners{} = entry) do
    WinnersForm.changeset(%{
      "won_on" => entry.won_on,
      "player_ids" => Enum.map(entry.players, & &1.id)
    })
  end

  @doc """
  The winners form for editing `entry` with the errors a submission would
  get, marked for display. Dispatches nothing.
  """
  def validate_winners_change(%Winners{} = entry, attrs, today \\ Date.utc_today()) do
    WinnersForm.validate_edit(entry, attrs, today)
  end

  @doc """
  Change an entry's date and winners on behalf of the user in `scope`, who is
  stored as `changed_by` on the resulting events.

  `entry` is the entry as loaded by `get_winners_for_edit/1`; `attrs` are the
  `Fskick.Schnipo.WinnersForm` params. The year cannot be changed, so the
  date must stay in it (and not be in the future).

  Returns once the projection shows the change — the date, every winner of
  the new list, and the removal of players no longer in it:
  - `{:ok, %ChangeSchnipoEntry{}}` on success
  - `{:ok, :unchanged}` when nothing differs; nothing is dispatched
  - `{:error, %Ecto.Changeset{}}` when the input is invalid
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def update_winners(
        %Scope{user: %{id: changed_by}},
        %Winners{} = entry,
        attrs,
        today \\ Date.utc_today()
      ) do
    with {:ok, command} <- WinnersForm.change_command(entry, attrs, changed_by, today) do
      if unchanged?(entry, command) do
        {:ok, :unchanged}
      else
        with :ok <- App.dispatch(command),
             :ok <- await_change(entry, command) do
          {:ok, command}
        end
      end
    end
  end

  defp unchanged?(%Winners{} = entry, %ChangeSchnipoEntry{} = command) do
    entry.won_on == command.won_on and
      MapSet.new(entry.players, & &1.id) == MapSet.new(command.player_ids)
  end

  defp await_change(%Winners{} = entry, %ChangeSchnipoEntry{} = command) do
    with {:ok, _} <- Projection.await(Winners, entry.year, match: &(&1.won_on == command.won_on)),
         :ok <- await_players(command) do
      await_removals(entry, command)
    end
  end

  defp await_players(%ChangeSchnipoEntry{year: year, player_ids: player_ids}) do
    Enum.reduce_while(player_ids, :ok, fn player_id, :ok ->
      case Projection.await_by(WinnerPlayer, year: year, player_id: player_id) do
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp await_removals(%Winners{players: players, year: year}, %ChangeSchnipoEntry{} = command) do
    players
    |> Enum.map(& &1.id)
    |> Enum.reject(&(&1 in command.player_ids))
    |> Enum.reduce_while(:ok, fn player_id, :ok ->
      case Projection.await_absence_by(WinnerPlayer, year: year, player_id: player_id) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  @doc """
  Delete a year's entry on behalf of the user in `scope`, who is stored as
  `deleted_by` on `SchnipoEntryDeleted`. The year can be recorded again.

  `entry` is the entry as loaded by `get_winners_for_edit/1`. Returns once
  the entry and all its winner rows are gone from the read model:
  - `{:ok, :deleted}` on success
  - `{:error, :not_found}` if the entry was already deleted
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def delete_entry(%Scope{user: %{id: deleted_by}}, %Winners{players: players} = entry)
      when is_list(players) do
    with {:ok, command} <- DeleteSchnipoEntry.new(entry, deleted_by),
         :ok <- App.dispatch(command),
         :ok <- Projection.await_absence(Winners, entry.year),
         :ok <- await_winners_gone(entry) do
      {:ok, :deleted}
    end
  end

  defp await_winners_gone(%Winners{players: players, year: year}) do
    Enum.reduce_while(players, :ok, fn %Player{id: player_id}, :ok ->
      case Projection.await_absence_by(WinnerPlayer, year: year, player_id: player_id) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  @doc """
  Returns every year's entry, newest year first, each with its `:players`
  (sorted by name) preloaded.
  """
  def list_winners() do
    Repo.all(
      from w in Winners,
        order_by: [desc: w.year],
        preload: [players: ^from(p in Player, order_by: p.name)]
    )
  end

  @doc """
  Returns the years in which the player won the tournament, newest first.
  """
  def list_player_wins(player_id) when is_binary(player_id) do
    Repo.all(
      from w in WinnerPlayer,
        where: w.player_id == ^player_id,
        order_by: [desc: w.year],
        select: w.year
    )
  end
end
