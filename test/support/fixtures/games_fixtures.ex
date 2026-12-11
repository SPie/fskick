defmodule Fskick.GamesFixtures do
  @moduledoc """
  Test helpers for recording games.
  """

  alias Fskick.App
  alias Fskick.CQRS.Projection
  alias Fskick.Games
  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Games.Game
  alias Fskick.Games.PlayerResult

  @doc """
  Record a game through `Fskick.Games.create_game/2`, which returns once the
  game, its roster and the season's game count are projected.
  """
  def game_fixture(attrs) do
    {:ok, command} = Games.create_game(attrs)
    command
  end

  @doc """
  Record a game with one empty team, as found in legacy data. The context
  no longer accepts such games, so this dispatches `CreateGame` directly and
  waits for the game and its roster.

  `attrs` takes `:season_id`, `:team_a` and `:team_b` (player ids, one of
  them empty), `:outcome` and optionally `:played_at`.
  """
  def one_sided_game_fixture(attrs) do
    {:ok, command} =
      attrs
      |> Map.put(:game_id, Ecto.UUID.generate())
      |> Map.put_new(:played_at, DateTime.utc_now())
      |> CreateGame.new()

    :ok = App.dispatch(command)
    {:ok, _} = Projection.await(Game, command.game_id)

    Enum.each(command.team_a ++ command.team_b, fn player_id ->
      {:ok, _} = Projection.await_by(PlayerResult, player_id: player_id, game_id: command.game_id)
    end)

    command
  end
end
