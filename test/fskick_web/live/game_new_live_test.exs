defmodule FskickWeb.GameNewLiveTest do
  use FskickWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Fskick.Games
  alias Fskick.Players
  alias Fskick.Seasons

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/games/new")
  end

  describe "logged in without seasons" do
    setup :register_and_log_in_user

    test "points to season creation instead of showing the form", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/games/new")

      assert has_element?(view, "#no-seasons a[href='/seasons/new']", "Create a season")
      refute has_element?(view, "#game_form")
    end
  end

  describe "logged in" do
    setup :register_and_log_in_user

    setup do
      unique = System.unique_integer([:positive])
      {:ok, active} = Seasons.create_season("active-#{unique}", activate: true)
      {:ok, other} = Seasons.create_season("other-#{unique}")
      {:ok, alice} = Players.create_player("Alice-#{unique}")
      {:ok, alfred} = Players.create_player("Alfred-#{unique}")
      {:ok, bob} = Players.create_player("Bob-#{unique}")

      %{active: active, other: other, alice: alice, alfred: alfred, bob: bob}
    end

    defp search(view, team, query) do
      view |> element("##{team}-search") |> render_change(%{"team" => team, "query" => query})
    end

    defp add(view, team, player) do
      search(view, team, player.name)

      view
      |> element("##{team}-suggestions button[phx-value-id='#{player.id}']")
      |> render_click()
    end

    defp chip?(view, team, player) do
      has_element?(view, "##{team}-players li", player.name)
    end

    test "preselects the season from the query and falls back to the active one", %{
      conn: conn,
      active: active,
      other: other
    } do
      {:ok, view, _html} = live(conn, ~p"/games/new?season=#{other.id}")
      assert has_element?(view, "#game_season_id option[selected][value='#{other.id}']")

      {:ok, view, _html} = live(conn, ~p"/games/new?season=nope")
      assert has_element?(view, "#game_season_id option[selected]", "#{active.name} ●")
      assert has_element?(view, "#game_played_at[value='#{Date.utc_today()}']")
    end

    test "suggests matching players and adds one by click", %{
      conn: conn,
      alice: alice,
      alfred: alfred,
      bob: bob
    } do
      {:ok, view, _html} = live(conn, ~p"/games/new")

      search(view, "team_a", "al")
      assert has_element?(view, "#team_a-suggestions", alice.name)
      assert has_element?(view, "#team_a-suggestions", alfred.name)
      refute has_element?(view, "#team_a-suggestions", bob.name)

      view
      |> element("#team_a-suggestions button[phx-value-id='#{alice.id}']")
      |> render_click()

      assert chip?(view, "team_a", alice)
      refute has_element?(view, "#team_a-suggestions:not(.hidden)")
      assert_push_event(view, "game:player-added", %{team: :team_a})

      # A player already on a team is no longer suggested for either team.
      search(view, "team_b", "al")
      refute has_element?(view, "#team_b-suggestions", alice.name)
      assert has_element?(view, "#team_b-suggestions", alfred.name)
    end

    test "Enter adds the top match", %{conn: conn, alfred: alfred} do
      {:ok, view, _html} = live(conn, ~p"/games/new")

      view
      |> element("#team_b-search")
      |> render_submit(%{"team" => "team_b", "query" => "al"})

      assert chip?(view, "team_b", alfred)
    end

    test "removes a player", %{conn: conn, alice: alice} do
      {:ok, view, _html} = live(conn, ~p"/games/new")
      add(view, "team_a", alice)

      view
      |> element("#team_a-players button[aria-label='Remove #{alice.name}']")
      |> render_click()

      refute chip?(view, "team_a", alice)
    end

    test "previews the chosen outcome on the panels", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/games/new")

      view |> form("#game_form", game: %{outcome: "team_b_won"}) |> render_change()
      assert has_element?(view, "#team_b-panel.winner")
      assert has_element?(view, "#team_a-panel.loser")
      assert has_element?(view, "#outcome-team_b.selected")

      view |> form("#game_form", game: %{outcome: "draw"}) |> render_change()
      assert has_element?(view, "#outcome-draw.selected")
      refute has_element?(view, ".winner")
      refute has_element?(view, ".loser")
    end

    test "shows team and outcome errors only after submitting", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/games/new")

      refute has_element?(view, "#team_a-panel", "needs at least one player")

      view |> form("#game_form") |> render_submit()

      assert has_element?(view, "#team_a-panel", "needs at least one player")
      assert has_element?(view, "#team_b-panel", "needs at least one player")
      assert has_element?(view, "#outcome-error", "Choose the winner or a draw")
    end

    test "rejects a future date", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/games/new")
      tomorrow = Date.add(Date.utc_today(), 1)

      view |> form("#game_form", game: %{played_at: tomorrow}) |> render_change()

      assert has_element?(view, "#game_form", "can't be in the future")
    end

    test "records the game in the chosen season and shows it on the overview", %{
      conn: conn,
      other: other,
      alice: alice,
      bob: bob
    } do
      {:ok, view, _html} = live(conn, ~p"/games/new")
      add(view, "team_a", alice)
      add(view, "team_b", bob)

      result =
        view
        |> form("#game_form", game: %{season_id: other.id, outcome: "team_a_won"})
        |> render_submit()

      {:ok, games, html} = follow_redirect(result, conn, ~p"/games?season=#{other.id}")
      assert html =~ "Game recorded."
      assert has_element?(games, "#games .winner", alice.name)
      assert has_element?(games, "#games .loser", bob.name)

      assert [game] = Games.list_season_games(other.id)
      assert Date.compare(DateTime.to_date(game.played_at), Date.utc_today()) == :eq
    end

    test "cancel returns to the selected season's games", %{conn: conn, other: other} do
      {:ok, view, _html} = live(conn, ~p"/games/new?season=#{other.id}")

      assert has_element?(view, "a[href='/games?season=#{other.id}']", "Cancel")
    end
  end
end
