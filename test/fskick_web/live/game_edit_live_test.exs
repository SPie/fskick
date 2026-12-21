defmodule FskickWeb.GameEditLiveTest do
  use FskickWeb.ConnCase

  import Phoenix.LiveViewTest
  import Fskick.GamesFixtures

  alias Fskick.Games
  alias Fskick.Games.PlayerResult
  alias Fskick.Players
  alias Fskick.Repo
  alias Fskick.Seasons

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/games/#{Ecto.UUID.generate()}/edit")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    setup do
      unique = System.unique_integer([:positive])
      {:ok, season} = Seasons.create_season("season-#{unique}", activate: true)
      {:ok, alice} = Players.create_player("Alice-#{unique}")
      {:ok, bob} = Players.create_player("Bob-#{unique}")
      {:ok, carol} = Players.create_player("Carol-#{unique}")

      game =
        game_fixture(%{
          season_name: season.name,
          team_a_names: [alice.name, bob.name],
          team_b_names: [carol.name],
          outcome: :team_a_won,
          played_at: ~D[2026-03-01]
        })

      %{season: season, alice: alice, bob: bob, carol: carol, game: game}
    end

    defp result(player, game),
      do: Repo.get_by(PlayerResult, player_id: player.id, game_id: game.game_id)

    test "redirects to the games for an unknown game", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/games"}}} =
               live(conn, ~p"/games/#{Ecto.UUID.generate()}/edit")
    end

    test "starts with the game's date, season, teams and outcome", ctx do
      %{conn: conn, game: game, season: season, alice: alice, bob: bob, carol: carol} = ctx

      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      assert has_element?(view, "#game-season", season.name)
      assert has_element?(view, "#game_played_at[value='2026-03-01']")
      assert has_element?(view, "#team_a-players li", alice.name)
      assert has_element?(view, "#team_a-players li", bob.name)
      assert has_element?(view, "#team_b-players li", carol.name)
      assert has_element?(view, "#outcome-team_a.selected")
      assert has_element?(view, "#team_a-panel.winner")
    end

    test "changes the outcome and the date", ctx do
      %{conn: conn, game: game, alice: alice, carol: carol} = ctx
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      view
      |> form("#game_form", game: %{outcome: "team_b_won", played_at: "2026-02-20"})
      |> render_submit()

      assert_redirect(view, ~p"/games?season=#{game.season_id}")

      changed = Repo.get(Games.Game, game.game_id)
      assert changed.outcome == "team_b_won"
      assert changed.played_at == ~U[2026-02-20 12:00:00.000000Z]
      refute result(alice, game).won
      assert result(carol, game).won
    end

    test "removes and adds players", ctx do
      %{conn: conn, game: game, bob: bob, carol: carol} = ctx
      {:ok, dave} = Players.create_player("Dave-#{System.unique_integer([:positive])}")
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      view
      |> element("#team_a-players button[aria-label='Remove #{bob.name}']")
      |> render_click()

      view |> element("#team_b-query") |> render_hook("search", %{"query" => dave.name})

      view
      |> element("#team_b-suggestions button[phx-value-id='#{dave.id}']")
      |> render_click()

      view |> form("#game_form") |> render_submit()
      assert_redirect(view, ~p"/games?season=#{game.season_id}")

      assert result(bob, game) == nil
      assert result(dave, game).team == "b"
      assert result(carol, game).team == "b"
    end

    test "asks for confirmation, and cancelling keeps the game", ctx do
      %{conn: conn, game: game} = ctx
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      refute has_element?(view, "#confirm-delete")
      view |> element("#delete-game") |> render_click()
      assert has_element?(view, "#confirm-delete")
      refute has_element?(view, "#delete-game")

      view |> element("#cancel-delete") |> render_click()
      refute has_element?(view, "#confirm-delete")
      assert has_element?(view, "#delete-game")
      assert Repo.get(Games.Game, game.game_id)
    end

    test "deletes the game after confirmation", ctx do
      %{conn: conn, game: game, alice: alice} = ctx
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      view |> element("#delete-game") |> render_click()
      view |> element("#confirm-delete-button") |> render_click()

      assert_redirect(view, ~p"/games?season=#{game.season_id}")
      assert Repo.get(Games.Game, game.game_id) == nil
      assert result(alice, game) == nil
    end

    test "moves a player to the other team", ctx do
      %{conn: conn, game: game, bob: bob} = ctx
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      view
      |> element("#team_a-players button[aria-label='Remove #{bob.name}']")
      |> render_click()

      view |> element("#team_b-query") |> render_hook("add_top", %{"query" => bob.name})
      assert has_element?(view, "#team_b-players li", bob.name)

      view |> form("#game_form") |> render_submit()
      assert_redirect(view, ~p"/games?season=#{game.season_id}")

      assert result(bob, game).team == "b"
    end

    test "leaves the game alone when nothing changed", %{conn: conn, game: game} do
      before = game_played_at(game)
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      view |> form("#game_form") |> render_submit()

      assert_redirect(view, ~p"/games?season=#{game.season_id}")
      assert game_played_at(game) == before
    end

    test "shows team errors after submitting and keeps the game", ctx do
      %{conn: conn, game: game, carol: carol} = ctx
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")

      view
      |> element("#team_b-players button[aria-label='Remove #{carol.name}']")
      |> render_click()

      refute has_element?(view, "#team_b-panel", "needs at least one player")
      view |> form("#game_form") |> render_submit()

      assert has_element?(view, "#team_b-panel", "needs at least one player")
      assert result(carol, game)
    end

    test "rejects a future date", %{conn: conn, game: game} do
      {:ok, view, _html} = live(conn, ~p"/games/#{game.game_id}/edit")
      tomorrow = Date.utc_today() |> Date.add(1) |> Date.to_iso8601()

      view |> form("#game_form", game: %{played_at: tomorrow}) |> render_submit()

      assert has_element?(view, "#game_form", "can't be in the future")
    end

    defp game_played_at(game), do: Repo.get(Games.Game, game.game_id).played_at
  end
end
