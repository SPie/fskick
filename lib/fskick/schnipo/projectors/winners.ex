defmodule Fskick.Schnipo.Projectors.Winners do
  @moduledoc """
  Projects `WinnersRecorded` events into the `schnipo_winners` read model,
  one row per year.
  """

  use Commanded.Projections.Ecto,
    application: Fskick.App,
    repo: Fskick.Repo,
    name: "Fskick.Schnipo.Projectors.Winners.v1"

  alias Fskick.Schnipo.Winners
  alias Fskick.Schnipo.Events.WinnersRecorded

  project(%WinnersRecorded{} = event, metadata, fn multi ->
    Ecto.Multi.insert(multi, :entry, %Winners{
      year: event.year,
      won_on: coerce_date(event.won_on),
      player_ids: event.player_ids,
      created_at: metadata.created_at
    })
  end)

  defp coerce_date(%Date{} = date), do: date
  defp coerce_date(value) when is_binary(value), do: Date.from_iso8601!(value)
end
