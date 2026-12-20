defmodule Fskick.Schnipo.Projectors.Winners do
  @moduledoc """
  Projects `WinnersRecorded` events into the `schnipo_winners` read model,
  one row per year, and one `schnipo_winner_players` row per winning player.
  Both are written in one `Ecto.Multi`, so a year never appears without its
  winners.
  """

  use Commanded.Projections.Ecto,
    application: Fskick.App,
    repo: Fskick.Repo,
    name: "Fskick.Schnipo.Projectors.Winners.v1"

  alias Fskick.Schnipo.Events.WinnersRecorded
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

  defp coerce_date(%Date{} = date), do: date
  defp coerce_date(value) when is_binary(value), do: Date.from_iso8601!(value)
end
