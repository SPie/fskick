defmodule Fskick.Games do
  @moduledoc """
  Games context: write side dispatches `CreateGame`, `AddPlayerToGame` and
  `ChangeGame` commands through `Fskick.App`, then waits for the
  projectors to catch up so the read model is consistent on return.

  New games go through `Fskick.Games.GameForm`, whether entered in the web
  interface (`record_game/3`, by ids) or by name (`create_game/2`, which
  resolves player and season names to ids first). Commands carry UUIDs
  only.
  """

  import Ecto.Query, only: [from: 2]

  alias Fskick.App
  alias Fskick.CQRS.Projection
  alias Fskick.Games.Commands.AddPlayerToGame
  alias Fskick.Games.Commands.ChangeGame
  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Games.Commands.DeleteGame
  alias Fskick.Games.Game
  alias Fskick.Games.GameForm
  alias Fskick.Games.PlayerResult
  alias Fskick.Players
  alias Fskick.Players.Player
  alias Fskick.Repo
  alias Fskick.Seasons
  alias Fskick.Users.Scope

  @doc """
  Record a new game by player and season names, without an acting user —
  the entry point of `mix fskick.games.new`.

  Resolves the names to ids and then follows the same path as
  `record_game/3`, so the same rules apply: both teams need a player and
  the date cannot lie in the future.

  `attrs` is a map with:
  - `:team_a_names` — list of player names (required, non-empty)
  - `:team_b_names` — list of player names (required, non-empty)
  - `:outcome` — `:team_a_won | :team_b_won | :draw` (required)
  - `:played_at` — `Date.t()` (optional; defaults to today, UTC)
  - `:season_name` — string (optional; defaults to the active season)

  Returns `{:ok, %CreateGame{}}` once the game is projected (see
  `record_game/3`), or:
  - `{:error, :no_active_season}` if `:season_name` is omitted and none is active
  - `{:error, {:season_not_found, name}}` if the named season does not exist
  - `{:error, {:players_not_found, [name, ...]}}` for unknown player names
  - `{:error, %Ecto.Changeset{}}` for validation failures
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def create_game(attrs, now \\ DateTime.utc_now()) when is_map(attrs) do
    with {:ok, season} <- resolve_season(Map.get(attrs, :season_name)),
         {:ok, team_a_ids} <- resolve_players(Map.get(attrs, :team_a_names, [])),
         {:ok, team_b_ids} <- resolve_players(Map.get(attrs, :team_b_names, [])) do
      insert_game(
        %{
          season_id: season.id,
          played_at: Map.get(attrs, :played_at) || DateTime.to_date(now),
          team_a: team_a_ids,
          team_b: team_b_ids,
          outcome: Map.get(attrs, :outcome)
        },
        nil,
        now
      )
    end
  end

  @doc """
  The game creation form without validation, for the initial render.
  `attrs` typically preset the season and today's date.
  """
  def change_new_game(attrs \\ %{}) do
    GameForm.changeset(attrs)
  end

  @doc """
  The game creation form with the errors a submission would get, marked for
  display. Dispatches nothing.
  """
  def validate_new_game(attrs, now \\ DateTime.utc_now()) do
    GameForm.validate(attrs, now)
  end

  @doc """
  Record a game entered in the web interface, on behalf of the user in
  `scope`, who is stored as `created_by` on `GameCreated`.

  `attrs` are the `Fskick.Games.GameForm` params: `season_id`, `played_at`
  (a date, today or earlier), `team_a` and `team_b` (non-empty lists of
  player ids) and `outcome`.

  Returns `{:ok, %CreateGame{}}` once the game and its roster are projected, or:
  - `{:error, %Ecto.Changeset{}}` when the input is invalid
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def record_game(%Scope{user: %{id: created_by}}, attrs, now \\ DateTime.utc_now()) do
    insert_game(attrs, created_by, now)
  end

  # The path shared by `create_game/2` and `record_game/3`: validates the
  # `GameForm` attrs, dispatches the resulting `CreateGame` and waits for
  # every projection the overview and the standings read: the game row and
  # each roster row (game counts and standings are derived from those).
  defp insert_game(attrs, created_by, now) do
    with {:ok, command} <- GameForm.command(attrs, created_by, now),
         :ok <- App.dispatch(command),
         {:ok, _} <- Projection.await(Game, command.game_id),
         :ok <- await_roster(command) do
      {:ok, command}
    end
  end

  defp await_roster(%CreateGame{game_id: game_id} = command) do
    Enum.reduce_while(command.team_a ++ command.team_b, :ok, fn player_id, :ok ->
      case Projection.await_by(PlayerResult, player_id: player_id, game_id: game_id) do
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp resolve_season(nil) do
    case Seasons.get_active_season() do
      nil -> {:error, :no_active_season}
      season -> {:ok, season}
    end
  end

  defp resolve_season(name) when is_binary(name) do
    case Seasons.get_season_by_name(name) do
      nil -> {:error, {:season_not_found, name}}
      season -> {:ok, season}
    end
  end

  defp resolve_players(names) when is_list(names) do
    trimmed =
      names
      |> Enum.map(&trim/1)
      |> Enum.reject(&(&1 == ""))

    found =
      Repo.all(from p in Player, where: p.name in ^trimmed, select: {p.name, p.id})
      |> Map.new()

    case Enum.split_with(trimmed, &Map.has_key?(found, &1)) do
      {_present, []} ->
        {:ok, Enum.map(trimmed, &Map.fetch!(found, &1))}

      {_present, missing} ->
        {:error, {:players_not_found, Enum.uniq(missing)}}
    end
  end

  defp trim(value) when is_binary(value), do: String.trim(value)

  @doc """
  Add a player to a game that has already been recorded — someone who
  turned up late, or who was missed when the game was entered.

  `game_id` is the game's UUID, `player_name` the player's name, and
  `team` either `:team_a` or `:team_b`. The player inherits the game's
  season, kickoff time and outcome, so their result slots into the right
  chronological position in every streak and ranking.

  Returns `{:ok, %AddPlayerToGame{}}` on success, or:
  - `{:error, {:game_not_found, game_id}}` if no such game exists
  - `{:error, {:player_not_found, name}}` if no such player exists
  - `{:error, :already_in_game}` if the player is already on either team
  - `{:error, %Ecto.Changeset{}}` for structural validation failures
  - `{:error, reason}` for dispatch failures
  """
  def add_player_to_game(game_id, player_name, team) do
    with {:ok, game} <- resolve_game(game_id),
         {:ok, player} <- resolve_player(player_name),
         {:ok, %AddPlayerToGame{} = command} <-
           AddPlayerToGame.new(%{
             game_id: game.id,
             player_id: player.id,
             team: team
           }),
         :ok <- App.dispatch(command),
         {:ok, _} <- Projection.await_by(PlayerResult, player_id: player.id, game_id: game.id) do
      {:ok, command}
    end
  end

  defp resolve_game(game_id) when is_binary(game_id) do
    with {:ok, uuid} <- Ecto.UUID.cast(game_id),
         %Game{} = game <- Repo.get(Game, uuid) do
      {:ok, game}
    else
      _ -> {:error, {:game_not_found, game_id}}
    end
  end

  defp resolve_player(name) when is_binary(name) do
    case Players.get_player_by_name(String.trim(name)) do
      nil -> {:error, {:player_not_found, name}}
      player -> {:ok, player}
    end
  end

  @doc """
  Returns the games of a season, newest first, each with its rosters.

  Each `%Game{}` has its `:player_results` preloaded, sorted by player
  name, each with its `:player` preloaded. Rosters are read from
  `player_results`, so players added after the game was recorded are
  included. Use `team_players/2` to get one team's players.
  """
  def list_season_games(season_id) do
    Repo.all(
      from g in Game,
        where: g.season_id == ^season_id,
        order_by: [desc: g.played_at, desc: g.created_at],
        preload: [player_results: ^roster_query()]
    )
  end

  defp roster_query() do
    from r in PlayerResult,
      join: p in assoc(r, :player),
      order_by: [asc: p.name],
      preload: [player: p]
  end

  @doc """
  Returns the game with the given id, its rosters preloaded as
  `list_season_games/1` does, or `nil` when there is no such game.
  """
  def get_game_for_edit(id) when is_binary(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Game{} = game <- Repo.get(Game, uuid) do
      Repo.preload(game, player_results: roster_query())
    else
      _ -> nil
    end
  end

  @doc """
  The game editing form without validation, for the initial render: the
  game's current date, teams and outcome.
  """
  def change_game(%Game{} = game) do
    GameForm.changeset(%{
      "season_id" => game.season_id,
      "played_at" => DateTime.to_date(game.played_at),
      "team_a" => Enum.map(team_players(game, :team_a), & &1.id),
      "team_b" => Enum.map(team_players(game, :team_b), & &1.id),
      "outcome" => game.outcome
    })
  end

  @doc """
  The game editing form with the errors a submission would get, marked for
  display. Dispatches nothing. `attrs` are string-keyed form params.
  """
  def validate_game_change(%Game{} = game, attrs, now \\ DateTime.utc_now()) do
    GameForm.validate_edit(game, attrs, now)
  end

  @doc """
  Change a game's outcome, date and rosters on behalf of the user in
  `scope`, who is stored as `changed_by` on the resulting events.

  `game` is the game as loaded by `get_game_for_edit/1`; `attrs` are the
  string-keyed `Fskick.Games.GameForm` params — `played_at` (a date, today
  or earlier), `team_a` and `team_b` (the complete target rosters) and
  `outcome`. The season cannot be changed. A date left unchanged keeps the
  stored kickoff time.

  Returns once the projections show the change — the game row, every
  roster row of the new rosters, and the removal of players no longer in
  the game:
  - `{:ok, %ChangeGame{}}` on success
  - `{:ok, :unchanged}` when nothing differs; nothing is dispatched
  - `{:error, %Ecto.Changeset{}}` when the input is invalid
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def update_game(
        %Scope{user: %{id: changed_by}},
        %Game{} = game,
        attrs,
        now \\ DateTime.utc_now()
      ) do
    with {:ok, command} <- GameForm.change_command(game, attrs, changed_by, now) do
      if unchanged?(game, command) do
        {:ok, :unchanged}
      else
        with :ok <- App.dispatch(command),
             :ok <- await_change(game, command) do
          {:ok, command}
        end
      end
    end
  end

  defp unchanged?(%Game{} = game, %ChangeGame{} = command) do
    game.outcome == Atom.to_string(command.outcome) and
      DateTime.compare(game.played_at, command.played_at) == :eq and
      roster_ids(game, :team_a) == MapSet.new(command.team_a) and
      roster_ids(game, :team_b) == MapSet.new(command.team_b)
  end

  defp roster_ids(%Game{player_results: results}, team) do
    column = team_column(team)
    for(%PlayerResult{team: ^column, player_id: id} <- results, do: id) |> MapSet.new()
  end

  defp await_change(%Game{} = game, %ChangeGame{} = command) do
    outcome = Atom.to_string(command.outcome)

    with {:ok, _} <-
           Projection.await(Game, game.id,
             match: &(&1.outcome == outcome and same_instant?(&1.played_at, command.played_at))
           ),
         :ok <- await_rows(command, :team_a),
         :ok <- await_rows(command, :team_b) do
      await_removals(game, command)
    end
  end

  # Every player of the new rosters has a row with the new team, result and
  # kickoff time — the rows of players who stayed are updated by the
  # outcome and reschedule events, the rows of added players are written.
  defp await_rows(%ChangeGame{} = command, team) do
    column = team_column(team)
    won = won?(command.outcome, team)

    command
    |> Map.fetch!(team)
    |> Enum.reduce_while(:ok, fn player_id, :ok ->
      case Projection.await_by(PlayerResult, [player_id: player_id, game_id: command.game_id],
             match:
               &(&1.team == column and &1.won == won and
                   same_instant?(&1.played_at, command.played_at))
           ) do
        {:ok, _} -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp await_removals(%Game{player_results: results} = game, %ChangeGame{} = command) do
    remaining = MapSet.new(command.team_a ++ command.team_b)

    results
    |> Enum.map(& &1.player_id)
    |> Enum.reject(&MapSet.member?(remaining, &1))
    |> Enum.reduce_while(:ok, fn player_id, :ok ->
      case Projection.await_absence_by(PlayerResult, player_id: player_id, game_id: game.id) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  defp same_instant?(left, right), do: DateTime.compare(left, right) == :eq

  @doc """
  Delete a game on behalf of the user in `scope`, who is stored as
  `deleted_by` on `GameDeleted`. The game no longer counts for standings,
  streaks or game counts.

  `game` is the game as loaded by `get_game_for_edit/1`. Returns once the
  game row and every roster row are gone from the read model:
  - `{:ok, :deleted}` on success
  - `{:error, :not_found}` if the game was already deleted
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def delete_game(%Scope{user: %{id: deleted_by}}, %Game{player_results: results} = game)
      when is_list(results) do
    with {:ok, command} <- DeleteGame.new(game, deleted_by),
         :ok <- App.dispatch(command),
         :ok <- Projection.await_absence(Game, game.id) do
      await_roster_gone(game)
    end
  end

  defp await_roster_gone(%Game{player_results: results} = game) do
    Enum.reduce_while(results, :ok, fn %PlayerResult{player_id: player_id}, :ok ->
      case Projection.await_absence_by(PlayerResult, player_id: player_id, game_id: game.id) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
    |> case do
      :ok -> {:ok, :deleted}
      error -> error
    end
  end

  # A draw counts as a win for both teams.
  defp won?(:draw, _team), do: true
  defp won?(:team_a_won, :team_a), do: true
  defp won?(:team_b_won, :team_b), do: true
  defp won?(_outcome, _team), do: false

  @doc """
  Returns the players of one team (`:team_a` or `:team_b`) of a game whose
  `:player_results` are preloaded with their `:player`, in preload order.
  A team without players is an empty list.
  """
  def team_players(%Game{player_results: results}, team) do
    column = team_column(team)

    for %PlayerResult{team: ^column, player: player} <- results, do: player
  end

  defp team_column(:team_a), do: "a"
  defp team_column(:team_b), do: "b"

  @doc """
  Returns the total number of games recorded across all seasons, counted
  from the `games` read model.
  """
  def total_games_count() do
    Repo.aggregate(Game, :count)
  end

  @doc """
  Returns the number of games recorded in the given season, counted from
  the `games` read model. `0` when the season has no games.
  """
  def season_game_count(season_id) do
    Repo.aggregate(from(g in Game, where: g.season_id == ^season_id), :count)
  end
end
