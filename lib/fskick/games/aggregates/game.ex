defmodule Fskick.Games.Aggregates.Game do
  @moduledoc """
  Game aggregate root. Enforces state-dependent invariants only —
  structural validation lives on the command.

  The roster is held as a `player_id => :team_a | :team_b` map rather
  than two team lists: membership is the only question the aggregate
  ever asks of it, and a map makes that an `is_map_key/2` guard, so
  every invariant stays an `execute/2` head. Team ordering is a
  read-model concern — the events carry it, `Fskick.Games.PlayerResult`
  records it.

  Events carry the team as a **string**, like `outcome` does. They are
  JSON in the event store and `Fskick.EventStore.JsonSerializer` decodes
  with `keys: :atoms!`, which atomises keys but not values — so an atom
  written into an event would come back as a string whenever the
  aggregate is rebuilt from the store. Writing the string form keeps
  both paths identical; `team/1` converts back at that boundary.

  `ChangeGame` carries the complete target state; the aggregate emits only
  the events the difference calls for. They are plain facts
  (`GameOutcomeChanged`, `GameRescheduled`, `PlayerRemovedFromGame`, and
  `PlayerAddedToGame` for additions) with no roster or old values, and the
  projectors give the same rows whatever order they arrive in. A player
  moved to the other team is a removal from one team plus an addition to the
  other.

  `DeleteGame` emits `GameDeleted`, which resets the state to an empty
  `%Game{}`: a deleted game answers every later command like one that never
  existed (`{:error, :not_found}`).
  """

  alias Fskick.Games.Aggregates.Game
  alias Fskick.Games.Commands.AddPlayerToGame
  alias Fskick.Games.Commands.ChangeGame
  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Games.Commands.DeleteGame
  alias Fskick.Games.Events.GameCreated
  alias Fskick.Games.Events.GameDeleted
  alias Fskick.Games.Events.GameOutcomeChanged
  alias Fskick.Games.Events.GameRescheduled
  alias Fskick.Games.Events.PlayerAddedToGame
  alias Fskick.Games.Events.PlayerRemovedFromGame

  defstruct [:game_id, :season_id, :played_at, :outcome, roster: %{}]

  def execute(%Game{game_id: nil}, %CreateGame{} = command) do
    %GameCreated{
      game_id: command.game_id,
      season_id: command.season_id,
      played_at: command.played_at,
      team_a: command.team_a,
      team_b: command.team_b,
      outcome: Atom.to_string(command.outcome),
      created_by: command.created_by
    }
  end

  def execute(%Game{}, %CreateGame{}) do
    {:error, :already_created}
  end

  def execute(%Game{game_id: nil}, %AddPlayerToGame{}) do
    {:error, :not_found}
  end

  def execute(%Game{roster: roster}, %AddPlayerToGame{player_id: player_id})
      when is_map_key(roster, player_id) do
    {:error, :already_in_game}
  end

  def execute(%Game{} = state, %AddPlayerToGame{} = command) do
    # The season, kickoff time and outcome are enriched from aggregate
    # state so projectors never have to look the game up.
    %PlayerAddedToGame{
      game_id: command.game_id,
      player_id: command.player_id,
      team: Atom.to_string(command.team),
      season_id: state.season_id,
      played_at: state.played_at,
      outcome: state.outcome
    }
  end

  def execute(%Game{game_id: nil}, %DeleteGame{}) do
    {:error, :not_found}
  end

  def execute(%Game{}, %DeleteGame{} = command) do
    %GameDeleted{game_id: command.game_id, deleted_by: command.deleted_by}
  end

  def execute(%Game{game_id: nil}, %ChangeGame{}) do
    {:error, :not_found}
  end

  def execute(%Game{} = state, %ChangeGame{} = command) do
    target = Map.merge(roster(command.team_a, :team_a), roster(command.team_b, :team_b))
    outcome = Atom.to_string(command.outcome)

    # The events are facts about the change and none depends on another:
    # the projectors cope with any order, so this one is only a convention.
    # Players added get the *target* outcome and kickoff time, since that is
    # what the game is after the change.
    List.flatten([
      outcome_events(state, command, outcome),
      reschedule_events(state, command),
      removal_events(state, command, target),
      addition_events(state, command, outcome, target)
    ])
  end

  defp outcome_events(%Game{outcome: outcome}, _command, outcome), do: []

  defp outcome_events(%Game{}, command, outcome) do
    [
      %GameOutcomeChanged{
        game_id: command.game_id,
        outcome: outcome,
        changed_by: command.changed_by
      }
    ]
  end

  defp reschedule_events(%Game{played_at: played_at}, %ChangeGame{} = command) do
    if same_instant?(played_at, command.played_at) do
      []
    else
      [
        %GameRescheduled{
          game_id: command.game_id,
          played_at: command.played_at,
          changed_by: command.changed_by
        }
      ]
    end
  end

  # A player who is gone, or who moved to the other team, is removed from
  # the team they were on.
  defp removal_events(%Game{roster: roster}, command, target) do
    for {player_id, team} <- roster, Map.get(target, player_id) != team do
      %PlayerRemovedFromGame{
        game_id: command.game_id,
        player_id: player_id,
        team: Atom.to_string(team),
        changed_by: command.changed_by
      }
    end
  end

  # A player who is new, or who moved to the other team, is added to the
  # team they are on now.
  defp addition_events(%Game{roster: roster} = state, command, outcome, target) do
    for {player_id, team} <- target, Map.get(roster, player_id) != team do
      %PlayerAddedToGame{
        game_id: command.game_id,
        player_id: player_id,
        team: Atom.to_string(team),
        season_id: state.season_id,
        played_at: command.played_at,
        outcome: outcome
      }
    end
  end

  # After a rebuild from the event store the state holds the kickoff time as
  # the ISO string it was serialised to, so both sides are coerced first.
  defp same_instant?(left, right),
    do: DateTime.compare(to_datetime(left), to_datetime(right)) == :eq

  defp to_datetime(%DateTime{} = datetime), do: datetime

  defp to_datetime(value) when is_binary(value) do
    {:ok, datetime, _offset} = DateTime.from_iso8601(value)
    datetime
  end

  def apply(%Game{}, %GameDeleted{}), do: %Game{}

  def apply(%Game{} = state, %GameOutcomeChanged{outcome: outcome}) do
    %Game{state | outcome: outcome}
  end

  def apply(%Game{} = state, %GameRescheduled{played_at: played_at}) do
    %Game{state | played_at: played_at}
  end

  # Only the membership of the named team goes, so a player moved to the
  # other team survives whichever of the two events is applied first.
  def apply(%Game{} = state, %PlayerRemovedFromGame{} = event) do
    case Map.fetch(state.roster, event.player_id) do
      {:ok, team} ->
        if team(event.team) == team,
          do: %Game{state | roster: Map.delete(state.roster, event.player_id)},
          else: state

      :error ->
        state
    end
  end

  def apply(%Game{} = state, %GameCreated{} = event) do
    %Game{
      state
      | game_id: event.game_id,
        season_id: event.season_id,
        played_at: event.played_at,
        outcome: event.outcome,
        roster: Map.merge(roster(event.team_a, :team_a), roster(event.team_b, :team_b))
    }
  end

  def apply(%Game{} = state, %PlayerAddedToGame{} = event) do
    %Game{state | roster: Map.put(state.roster, event.player_id, team(event.team))}
  end

  defp roster(player_ids, team), do: Map.new(player_ids, &{&1, team})

  defp team("team_a"), do: :team_a
  defp team("team_b"), do: :team_b
end
