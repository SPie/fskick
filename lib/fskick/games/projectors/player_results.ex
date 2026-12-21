defmodule Fskick.Games.Projectors.PlayerResults do
  @moduledoc """
  Projects the game events (`GameCreated`, `PlayerAddedToGame` and the
  edits `GameOutcomeChanged`, `GameRescheduled`, `PlayerRemovedFromGame`,
  and `GameDeleted`, which removes all of a game's rows)
  into the `player_results` read model — one row per (player, game) carrying the
  player's outcome and the game's `played_at`. Backs `Fskick.Streaks`
  (last-N circles, longest winning/losing streak, current ongoing
  streaks) and the teammate/opponent self-joins in `Fskick.Players`.

  A player added to a game after the fact gets the *game's* `played_at`,
  not the time of the addition, so their result slots into the right
  chronological position in every streak.

  Draws follow the existing product rule: a `:draw` outcome is recorded
  as `won: true` for both teams. Rankings derive wins and games from
  these rows (`Fskick.Players.list_player_stats/1`), so this is the one
  place the rule lives.

  The `name:` is versioned (`.v1`) so a fresh deployment replays from
  the origin of the event store and backfills `player_results` from
  every existing `GameCreated`.
  """

  use Commanded.Projections.Ecto,
    application: Fskick.App,
    repo: Fskick.Repo,
    name: "Fskick.Games.Projectors.PlayerResults.v1"

  import Ecto.Query, only: [from: 2]

  alias Fskick.Games.Events.GameCreated
  alias Fskick.Games.Events.GameDeleted
  alias Fskick.Games.Events.GameOutcomeChanged
  alias Fskick.Games.Events.GameRescheduled
  alias Fskick.Games.Events.PlayerAddedToGame
  alias Fskick.Games.Events.PlayerRemovedFromGame
  alias Fskick.Games.PlayerResult

  project(%GameCreated{} = event, _metadata, fn multi ->
    team_a_won = won?(event.outcome, :team_a)
    team_b_won = won?(event.outcome, :team_b)
    played_at = coerce_datetime(event.played_at)

    multi
    |> insert_results(:team_a, "a", event.team_a, event, played_at, team_a_won)
    |> insert_results(:team_b, "b", event.team_b, event, played_at, team_b_won)
  end)

  project(%PlayerAddedToGame{} = event, _metadata, fn multi ->
    team = team_tag(event.team)

    Ecto.Multi.insert(
      multi,
      :player_result,
      %PlayerResult{
        player_id: event.player_id,
        game_id: event.game_id,
        season_id: event.season_id,
        played_at: coerce_datetime(event.played_at),
        team: team_column(team),
        won: won?(event.outcome, team)
      },
      # A player moved to the other team arrives as a removal from one team
      # and an addition to the other, in either order: the addition takes
      # over the row, and the removal only deletes the team it names.
      on_conflict: {:replace, [:season_id, :played_at, :team, :won]},
      conflict_target: [:player_id, :game_id]
    )
  end)

  # The edit events below are facts about one game, so each updates the
  # game's rows by `game_id` (and team) and none needs the roster. They give
  # the same rows in any order: a row added with the new outcome and
  # `played_at` is already what these updates would make it, and a row about
  # to be removed is deleted afterwards either way.
  project(%GameOutcomeChanged{} = event, _metadata, fn multi ->
    Enum.reduce([:team_a, :team_b], multi, fn team, acc ->
      Ecto.Multi.update_all(
        acc,
        {:outcome, team},
        from(r in PlayerResult,
          where: r.game_id == ^event.game_id and r.team == ^team_column(team)
        ),
        set: [won: won?(event.outcome, team)]
      )
    end)
  end)

  project(%GameRescheduled{} = event, _metadata, fn multi ->
    Ecto.Multi.update_all(
      multi,
      :played_at,
      from(r in PlayerResult, where: r.game_id == ^event.game_id),
      set: [played_at: coerce_datetime(event.played_at)]
    )
  end)

  project(%PlayerRemovedFromGame{} = event, _metadata, fn multi ->
    Ecto.Multi.delete_all(
      multi,
      :player_result,
      from(r in PlayerResult,
        where:
          r.game_id == ^event.game_id and r.player_id == ^event.player_id and
            r.team == ^team_column(team_tag(event.team))
      )
    )
  end)

  project(%GameDeleted{} = event, _metadata, fn multi ->
    Ecto.Multi.delete_all(
      multi,
      :player_results,
      from(r in PlayerResult, where: r.game_id == ^event.game_id)
    )
  end)

  # The event carries the team as a string because that is its JSON wire
  # format; the atoms below are this projector's internal vocabulary.
  defp team_tag("team_a"), do: :team_a
  defp team_tag("team_b"), do: :team_b

  defp team_column(:team_a), do: "a"
  defp team_column(:team_b), do: "b"

  defp coerce_datetime(%DateTime{} = dt), do: dt

  defp coerce_datetime(value) when is_binary(value) do
    {:ok, dt, _offset} = DateTime.from_iso8601(value)
    dt
  end

  defp won?("team_a_won", :team_a), do: true
  defp won?("team_b_won", :team_b), do: true
  defp won?("draw", _team), do: true
  defp won?(_outcome, _team), do: false

  defp insert_results(multi, tag, team, player_ids, event, played_at, won) do
    player_ids
    |> Enum.with_index()
    |> Enum.reduce(multi, fn {player_id, idx}, acc ->
      Ecto.Multi.insert(
        acc,
        {:player_result, tag, idx},
        %PlayerResult{
          player_id: player_id,
          game_id: event.game_id,
          season_id: event.season_id,
          played_at: played_at,
          team: team,
          won: won
        },
        on_conflict: :nothing,
        conflict_target: [:player_id, :game_id]
      )
    end)
  end
end
