defmodule Fskick.GamesFixtures do
  @moduledoc """
  Test helpers for recording games.
  """

  alias Fskick.CQRS.Projection
  alias Fskick.Games
  alias Fskick.Games.Game
  alias Fskick.Games.PlayerResult

  @doc """
  Record a game through `Fskick.Games.create_game/1` and wait until the
  `games` row and every roster row in `player_results` are projected —
  `create_game/1` itself only awaits the game count.
  """
  def game_fixture(attrs) do
    {:ok, command} = Games.create_game(attrs)
    {:ok, _} = Projection.await(Game, command.game_id)

    Enum.each(command.team_a ++ command.team_b, fn player_id ->
      {:ok, _} = Projection.await_by(PlayerResult, player_id: player_id, game_id: command.game_id)
    end)

    command
  end
end
