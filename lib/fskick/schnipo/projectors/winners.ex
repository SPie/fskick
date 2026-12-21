defmodule Fskick.Schnipo.Projectors.Winners do
  @moduledoc """
  Projects `WinnersRecorded` and the edit events (`WinnersRescheduled`,
  `WinnerAdded`, `WinnerRemoved`) into the `schnipo_winners` read model,
  one row per year, and one `schnipo_winner_players` row per winning player.
  Both are written in one `Ecto.Multi`, so a year never appears without its
  winners.
  """

  use Commanded.Projections.Ecto,
    application: Fskick.App,
    repo: Fskick.Repo,
    name: "Fskick.Schnipo.Projectors.Winners.v1"

  import Ecto.Query, only: [from: 2]

  alias Fskick.Schnipo.Events.SchnipoEntryDeleted
  alias Fskick.Schnipo.Events.WinnerAdded
  alias Fskick.Schnipo.Events.WinnerRemoved
  alias Fskick.Schnipo.Events.WinnersRecorded
  alias Fskick.Schnipo.Events.WinnersRescheduled
  alias Fskick.Schnipo.WinnerPlayer
  alias Fskick.Schnipo.Winners

  project(%WinnersRecorded{} = event, metadata, fn multi ->
    multi
    |> Ecto.Multi.insert(:winners, %Winners{
      year: event.year,
      won_on: coerce_date(event.won_on),
      created_at: metadata.created_at
    })
    |> Ecto.Multi.insert_all(
      :players,
      WinnerPlayer,
      Enum.map(event.player_ids, &%{year: event.year, player_id: &1})
    )
  end)

  # The edit events below are facts about one year, so each touches only its
  # own rows by `year` (and player) and none needs the winners list. They give
  # the same rows in any order.
  project(%WinnersRescheduled{} = event, _metadata, fn multi ->
    Ecto.Multi.update_all(
      multi,
      :winners,
      from(w in Winners, where: w.year == ^event.year),
      set: [won_on: coerce_date(event.won_on)]
    )
  end)

  project(%WinnerAdded{} = event, _metadata, fn multi ->
    Ecto.Multi.insert(
      multi,
      :player,
      %WinnerPlayer{year: event.year, player_id: event.player_id},
      on_conflict: :nothing,
      conflict_target: [:year, :player_id]
    )
  end)

  project(%WinnerRemoved{} = event, _metadata, fn multi ->
    Ecto.Multi.delete_all(
      multi,
      :player,
      from(p in WinnerPlayer, where: p.year == ^event.year and p.player_id == ^event.player_id)
    )
  end)

  # Deletes the year's row and all its winner rows; the year can be recorded
  # again afterwards.
  project(%SchnipoEntryDeleted{} = event, _metadata, fn multi ->
    multi
    |> Ecto.Multi.delete_all(:winners, from(w in Winners, where: w.year == ^event.year))
    |> Ecto.Multi.delete_all(:players, from(p in WinnerPlayer, where: p.year == ^event.year))
  end)

  defp coerce_date(%Date{} = date), do: date
  defp coerce_date(value) when is_binary(value), do: Date.from_iso8601!(value)
end
