defmodule Fskick.Games.Projectors.Game do
  @moduledoc """
  Projects `GameCreated` events into the `games` read model — one row
  per game carrying the season, kickoff time and outcome — and applies
  `GameOutcomeChanged`, `GameRescheduled` and `GameDeleted` to it.

  This is the lookup surface for `Fskick.Games.add_player_to_game/3`,
  which resolves the game UUID here before dispatching against the
  aggregate. The roster is not stored — `Fskick.Games.PlayerResult`
  already holds one row per (player, game).

  The `name:` is versioned (`.v1`) so a fresh deployment replays from
  the origin of the event store and backfills `games` from every
  existing `GameCreated`.
  """

  use Commanded.Projections.Ecto,
    application: Fskick.App,
    repo: Fskick.Repo,
    name: "Fskick.Games.Projectors.Game.v1"

  import Ecto.Query, only: [from: 2]

  alias Fskick.Games.Events.GameCreated
  alias Fskick.Games.Events.GameDeleted
  alias Fskick.Games.Events.GameOutcomeChanged
  alias Fskick.Games.Events.GameRescheduled
  alias Fskick.Games.Game

  project(%GameCreated{} = event, metadata, fn multi ->
    Ecto.Multi.insert(multi, :game, %Game{
      id: event.game_id,
      season_id: event.season_id,
      played_at: coerce_datetime(event.played_at),
      outcome: event.outcome,
      created_at: metadata.created_at
    })
  end)

  project(%GameOutcomeChanged{} = event, _metadata, fn multi ->
    Ecto.Multi.update_all(multi, :game, from(g in Game, where: g.id == ^event.game_id),
      set: [outcome: event.outcome]
    )
  end)

  project(%GameRescheduled{} = event, _metadata, fn multi ->
    Ecto.Multi.update_all(multi, :game, from(g in Game, where: g.id == ^event.game_id),
      set: [played_at: coerce_datetime(event.played_at)]
    )
  end)

  project(%GameDeleted{} = event, _metadata, fn multi ->
    Ecto.Multi.delete_all(multi, :game, from(g in Game, where: g.id == ^event.game_id))
  end)

  defp coerce_datetime(%DateTime{} = dt), do: dt

  defp coerce_datetime(value) when is_binary(value) do
    {:ok, dt, _offset} = DateTime.from_iso8601(value)
    dt
  end
end
