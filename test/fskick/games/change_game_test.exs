defmodule Fskick.Games.ChangeGameTest do
  use Fskick.DataCase, async: false

  import Fskick.UsersFixtures

  alias Fskick.Games
  alias Fskick.Games.Commands.ChangeGame
  alias Fskick.Games.PlayerResult
  alias Fskick.Players
  alias Fskick.Seasons
  alias Fskick.Streaks
  alias Fskick.Users.Scope

  @now ~U[2026-12-11 18:30:00.123456Z]

  setup do
    unique = System.unique_integer([:positive])
    actor = user_fixture()
    {:ok, season} = Seasons.create_season("season-#{unique}")
    {:ok, alice} = Players.create_player("Alice-#{unique}")
    {:ok, bob} = Players.create_player("Bob-#{unique}")
    {:ok, carol} = Players.create_player("Carol-#{unique}")
    scope = Scope.for_user(actor)

    {:ok, command} =
      Games.record_game(
        scope,
        %{
          "season_id" => season.id,
          "played_at" => "2026-12-01",
          "team_a" => [alice.id, bob.id],
          "team_b" => [carol.id],
          "outcome" => "team_a_won"
        },
        @now
      )

    %{
      scope: scope,
      actor_id: actor.id,
      season: season,
      alice: alice,
      bob: bob,
      carol: carol,
      game_id: command.game_id
    }
  end

  defp edit(scope, game_id, season, changes) do
    game = Games.get_game_for_edit(game_id)

    game_attrs = %{
      "played_at" => Date.to_iso8601(DateTime.to_date(game.played_at)),
      "team_a" => Enum.map(Games.team_players(game, :team_a), & &1.id),
      "team_b" => Enum.map(Games.team_players(game, :team_b), & &1.id),
      "outcome" => game.outcome
    }

    attrs = Map.merge(game_attrs, changes)
    assert game.season_id == season.id
    Games.update_game(scope, game, attrs, @now)
  end

  defp result(player, game_id),
    do: Repo.get_by(PlayerResult, player_id: player.id, game_id: game_id)

  describe "update_game/4" do
    test "does nothing when nothing differs", %{scope: scope, season: season, game_id: game_id} do
      assert {:ok, :unchanged} = edit(scope, game_id, season, %{})
    end

    test "changes the outcome for both teams", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice, carol: carol} = ctx

      assert {:ok, %ChangeGame{changed_by: changed_by}} =
               edit(scope, game_id, season, %{"outcome" => "team_b_won"})

      assert changed_by == ctx.actor_id
      assert Repo.get(Games.Game, game_id).outcome == "team_b_won"
      refute result(alice, game_id).won
      assert result(carol, game_id).won
    end

    test "a draw counts as a win for everyone", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice, carol: carol} = ctx

      assert {:ok, _} = edit(scope, game_id, season, %{"outcome" => "draw"})
      assert result(alice, game_id).won
      assert result(carol, game_id).won
    end

    test "reschedules the game and its results, keeping the time for an unchanged date", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice} = ctx

      assert {:ok, command} = edit(scope, game_id, season, %{"played_at" => "2026-11-20"})
      assert command.played_at == ~U[2026-11-20 12:00:00.000000Z]
      assert Repo.get(Games.Game, game_id).played_at == command.played_at
      assert result(alice, game_id).played_at == command.played_at

      # The same date again keeps the stored 12:00.
      assert {:ok, :unchanged} = edit(scope, game_id, season, %{"played_at" => "2026-11-20"})
    end

    test "rejects a date in the future", %{scope: scope, season: season, game_id: game_id} do
      assert {:error, changeset} = edit(scope, game_id, season, %{"played_at" => "2026-12-12"})
      assert "can't be in the future" in errors_on(changeset).played_at
    end

    test "removes a player", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice, bob: bob, carol: carol} =
        ctx

      assert {:ok, _} = edit(scope, game_id, season, %{"team_a" => [alice.id]})
      assert result(bob, game_id) == nil
      assert result(alice, game_id)
      assert result(carol, game_id)
    end

    test "adds a player with the game's current outcome and date", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice, bob: bob, carol: carol} =
        ctx

      {:ok, dave} = Players.create_player("Dave-#{System.unique_integer([:positive])}")

      assert {:ok, _} =
               edit(scope, game_id, season, %{
                 "team_a" => [alice.id, bob.id],
                 "team_b" => [carol.id, dave.id],
                 "outcome" => "team_b_won"
               })

      row = result(dave, game_id)
      assert row.team == "b"
      assert row.won
      assert row.played_at == Repo.get(Games.Game, game_id).played_at
    end

    test "moves a player to the other team", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice, bob: bob, carol: carol} =
        ctx

      assert {:ok, _} =
               edit(scope, game_id, season, %{
                 "team_a" => [alice.id],
                 "team_b" => [carol.id, bob.id]
               })

      assert result(bob, game_id).team == "b"
      refute result(bob, game_id).won
      assert result(alice, game_id).team == "a"
    end

    test "changes everything at once and the standings follow", ctx do
      %{scope: scope, season: season, game_id: game_id, alice: alice, bob: bob, carol: carol} =
        ctx

      assert {:ok, _} =
               edit(scope, game_id, season, %{
                 "team_a" => [bob.id],
                 "team_b" => [carol.id, alice.id],
                 "outcome" => "team_b_won",
                 "played_at" => "2026-11-20"
               })

      stats = Map.new(Players.list_player_stats(season_id: season.id), &{&1.player_id, &1})
      assert stats[alice.id].games == 1 and stats[alice.id].wins == 1
      assert stats[bob.id].games == 1 and stats[bob.id].wins == 0
      assert stats[carol.id].wins == 1
      assert Games.season_game_count(season.id) == 1
      assert Streaks.last_results(alice.id) == [true]
    end

    test "a game left with an empty team needs a player added first", ctx do
      %{scope: scope, season: season, game_id: game_id} = ctx

      assert {:error, changeset} = edit(scope, game_id, season, %{"team_b" => []})
      assert "needs at least one player" in errors_on(changeset).team_b
    end
  end
end
