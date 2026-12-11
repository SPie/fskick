defmodule Fskick.Games.RecordGameTest do
  use Fskick.DataCase, async: false

  import Fskick.UsersFixtures

  alias Fskick.Games
  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Games.Events.GameCreated
  alias Fskick.Players
  alias Fskick.Seasons
  alias Fskick.Users.Scope

  @now ~U[2026-12-11 18:30:00.123456Z]

  setup do
    unique = System.unique_integer([:positive])
    actor = user_fixture()
    {:ok, season} = Seasons.create_season("season-#{unique}")
    {:ok, alice} = Players.create_player("Alice-#{unique}")
    {:ok, bob} = Players.create_player("Bob-#{unique}")
    {:ok, carol} = Players.create_player("Carol-#{unique}")

    attrs = %{
      "season_id" => season.id,
      "played_at" => "2026-12-11",
      "team_a" => [alice.id, bob.id],
      "team_b" => [carol.id],
      "outcome" => "team_b_won"
    }

    %{
      scope: Scope.for_user(actor),
      actor_id: actor.id,
      season: season,
      alice: alice,
      bob: bob,
      carol: carol,
      attrs: attrs
    }
  end

  defp game_created(game_id) do
    Fskick.App
    |> Commanded.EventStore.stream_forward("game-#{game_id}")
    |> Enum.map(& &1.data)
    |> Enum.find(&match?(%GameCreated{}, &1))
  end

  describe "record_game/3" do
    test "records the game in an inactive season, recording who entered it", %{
      scope: scope,
      actor_id: actor_id,
      season: season,
      attrs: attrs
    } do
      assert {:ok, %CreateGame{} = command} = Games.record_game(scope, attrs, @now)

      assert command.season_id == season.id
      assert command.created_by == actor_id
      assert game_created(command.game_id).created_by == actor_id

      assert [game] = Games.list_season_games(season.id)
      assert game.id == command.game_id
      assert game.outcome == "team_b_won"
      assert length(Games.team_players(game, :team_a)) == 2
      assert Games.season_game_count(season.id) == 1
    end

    test "stores the current time for a game played today", %{scope: scope, attrs: attrs} do
      assert {:ok, command} = Games.record_game(scope, attrs, @now)
      assert command.played_at == @now
    end

    test "stores noon UTC for a game on an earlier date", %{scope: scope, attrs: attrs} do
      attrs = Map.put(attrs, "played_at", "2026-12-01")

      assert {:ok, command} = Games.record_game(scope, attrs, @now)
      assert command.played_at == ~U[2026-12-01 12:00:00.000000Z]
    end

    test "rejects a date in the future", %{scope: scope, attrs: attrs} do
      attrs = Map.put(attrs, "played_at", "2026-12-12")

      assert {:error, changeset} = Games.record_game(scope, attrs, @now)
      assert "can't be in the future" in errors_on(changeset).played_at
    end

    test "requires a player on each team and an outcome", %{scope: scope, attrs: attrs} do
      attrs = Map.merge(attrs, %{"team_b" => [], "outcome" => nil})

      assert {:error, changeset} = Games.record_game(scope, attrs, @now)
      assert "needs at least one player" in errors_on(changeset).team_b
      assert "can't be blank" in errors_on(changeset).outcome
      refute Map.has_key?(errors_on(changeset), :team_a)
    end

    test "rejects an unknown season and unknown players", %{scope: scope, attrs: attrs} do
      attrs =
        Map.merge(attrs, %{
          "season_id" => Ecto.UUID.generate(),
          "team_b" => [Ecto.UUID.generate()]
        })

      assert {:error, changeset} = Games.record_game(scope, attrs, @now)
      assert "does not exist" in errors_on(changeset).season_id
      assert "contains unknown players" in errors_on(changeset).team_b
    end

    test "surfaces the command's overlap rule on the form", %{
      scope: scope,
      alice: alice,
      attrs: attrs
    } do
      attrs = Map.put(attrs, "team_b", [alice.id])

      assert {:error, changeset} = Games.record_game(scope, attrs, @now)
      assert "shares players with team_a" in errors_on(changeset).team_b
    end
  end

  describe "validate_new_game/2" do
    test "marks the form for display without dispatching", %{season: season, attrs: attrs} do
      changeset = Games.validate_new_game(Map.put(attrs, "team_a", []), @now)

      assert changeset.action == :validate
      assert "needs at least one player" in errors_on(changeset).team_a
      assert Games.season_game_count(season.id) == 0
    end

    test "is valid for a complete game", %{attrs: attrs} do
      assert Games.validate_new_game(attrs, @now).valid?
    end
  end

  describe "Players.search_players/2" do
    test "matches case-insensitively, sorted by name, excluding given ids", %{
      alice: alice,
      bob: bob,
      carol: carol
    } do
      unique = String.replace_prefix(alice.name, "Alice-", "")

      assert Enum.map(Players.search_players(" -#{unique} "), & &1.name) ==
               [alice.name, bob.name, carol.name]

      assert Enum.map(
               Players.search_players("-#{unique}", exclude: [bob.id], limit: 1),
               & &1.name
             ) ==
               [alice.name]

      assert [found] = Players.search_players("ALICE-#{unique}")
      assert found.id == alice.id
      assert Players.search_players("alice-#{unique}", exclude: [alice.id]) == []
    end

    test "matches nothing for a blank query and treats wildcards literally" do
      assert Players.search_players("  ") == []
      assert Players.search_players("%") == []
      assert Players.search_players("_") == []
    end
  end
end
