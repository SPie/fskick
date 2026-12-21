defmodule Fskick.Games.DeleteGameTest do
  use Fskick.DataCase, async: false

  import Fskick.UsersFixtures

  alias Fskick.Games
  alias Fskick.Games.Game
  alias Fskick.Games.PlayerResult
  alias Fskick.Players
  alias Fskick.Repo
  alias Fskick.Seasons
  alias Fskick.Users.Scope

  setup do
    unique = System.unique_integer([:positive])
    scope = Scope.for_user(user_fixture())
    {:ok, season} = Seasons.create_season("season-#{unique}")
    {:ok, alice} = Players.create_player("Alice-#{unique}")
    {:ok, bob} = Players.create_player("Bob-#{unique}")

    {:ok, command} =
      Games.record_game(scope, %{
        "season_id" => season.id,
        "played_at" => "2026-12-01",
        "team_a" => [alice.id],
        "team_b" => [bob.id],
        "outcome" => "team_a_won"
      })

    %{scope: scope, season: season, alice: alice, game: Games.get_game_for_edit(command.game_id)}
  end

  test "removes the game, its roster and its share of the standings", ctx do
    %{scope: scope, season: season, alice: alice, game: game} = ctx

    assert Games.season_game_count(season.id) == 1

    assert games_of(season, alice) == 1

    assert {:ok, :deleted} = Games.delete_game(scope, game.id)

    assert Repo.get(Game, game.id) == nil
    assert Repo.all(from r in PlayerResult, where: r.game_id == ^game.id) == []
    assert Games.season_game_count(season.id) == 0
    assert Games.list_season_games(season.id) == []
    assert games_of(season, alice) == 0
  end

  defp games_of(season, player) do
    case Enum.find(Players.list_player_stats(season_id: season.id), &(&1.player_id == player.id)) do
      nil -> 0
      stat -> stat.games
    end
  end

  test "reports a game that is already deleted", %{scope: scope, game: game} do
    assert {:ok, :deleted} = Games.delete_game(scope, game.id)
    assert {:error, :not_found} = Games.delete_game(scope, game.id)
  end
end
