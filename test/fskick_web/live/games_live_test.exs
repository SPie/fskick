defmodule FskickWeb.GamesLiveTest do
  use FskickWeb.ConnCase
  import Phoenix.LiveViewTest
  import Fskick.GamesFixtures

  alias Fskick.Players
  alias Fskick.Seasons

  test "is linked from the navigation", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "nav a[href='/games']", "Games")
  end

  test "renders an empty page without seasons", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/games")
    refute has_element?(view, "select[name=season]")
    refute has_element?(view, "#games > div")
  end

  describe "with games" do
    setup do
      unique = System.unique_integer([:positive])
      {:ok, empty} = Seasons.create_season("empty-#{unique}")
      {:ok, season} = Seasons.create_season("season-#{unique}", activate: true)
      {:ok, alice} = Players.create_player("Alice-#{unique}")
      {:ok, bob} = Players.create_player("Bob-#{unique}")

      won =
        game_fixture(%{
          team_a_names: [alice.name],
          team_b_names: [bob.name],
          outcome: :team_a_won,
          played_at: ~D[2026-03-01]
        })

      draw =
        one_sided_game_fixture(%{
          season_id: season.id,
          team_a: [bob.id],
          team_b: [],
          outcome: :draw,
          played_at: ~U[2026-03-08 19:00:00.000000Z]
        })

      %{empty: empty, season: season, alice: alice, bob: bob, won: won, draw: draw}
    end

    test "shows the active season's games newest first", %{conn: conn, won: won, draw: draw} do
      {:ok, view, _html} = live(conn, ~p"/games")

      assert has_element?(view, "#games-count", "2 games")

      ids =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#games > div")
        |> LazyHTML.attribute("id")

      assert ids == ["games-#{draw.game_id}", "games-#{won.game_id}"]
    end

    test "shows the date, the winner and linked player names", %{
      conn: conn,
      won: won,
      alice: alice,
      bob: bob
    } do
      {:ok, view, _html} = live(conn, ~p"/games")
      card = "#games-#{won.game_id}"

      assert has_element?(view, card, "01.03.2026")
      assert has_element?(view, "#{card} .winner", "Team A")
      assert has_element?(view, "#{card} .winner a[href='/players/#{alice.id}']", alice.name)
      assert has_element?(view, "#{card} .loser a[href='/players/#{bob.id}']", bob.name)
      refute has_element?(view, "#{card} .draw")
    end

    test "marks a draw and an empty team", %{conn: conn, draw: draw} do
      {:ok, view, _html} = live(conn, ~p"/games")
      card = "#games-#{draw.game_id}"

      assert has_element?(view, "#{card} .draw", "Draw")
      refute has_element?(view, "#{card} .winner")
      refute has_element?(view, "#{card} .loser")
      assert has_element?(view, "#{card} .team li", "—")
    end

    test "switches seasons and shows nothing for a season without games", %{
      conn: conn,
      empty: empty,
      season: season,
      won: won
    } do
      {:ok, view, _html} = live(conn, ~p"/games")

      view |> element("form[phx-change=change_season]") |> render_change(%{season: empty.id})
      assert has_element?(view, "option[selected]", empty.name)
      refute has_element?(view, "#games-count")
      refute has_element?(view, "#games > div")

      view |> element("form[phx-change=change_season]") |> render_change(%{season: season.id})
      assert has_element?(view, "#games-#{won.game_id}")
    end

    test "preselects the season from ?season=", %{conn: conn, empty: empty} do
      {:ok, view, _html} = live(conn, ~p"/games?season=#{empty.id}")
      assert has_element?(view, "option[selected]", empty.name)
      refute has_element?(view, "#games > div")
    end

    test "hides the New game button from anonymous visitors", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/games")
      refute has_element?(view, "#new-game")
    end

    test "offers an Edit link on every game to logged-in users only", %{conn: conn, won: won} do
      {:ok, view, _html} = live(conn, ~p"/games")
      refute has_element?(view, "#edit-#{won.game_id}")

      conn = log_in_user(conn, Fskick.UsersFixtures.user_fixture())
      {:ok, view, _html} = live(conn, ~p"/games")
      assert has_element?(view, "#edit-#{won.game_id}[href='/games/#{won.game_id}/edit']")
    end

    test "offers a New game button for the selected season", %{
      conn: conn,
      empty: empty,
      season: season
    } do
      conn = log_in_user(conn, Fskick.UsersFixtures.user_fixture())
      {:ok, view, _html} = live(conn, ~p"/games")
      assert has_element?(view, "#new-game[href='/games/new?season=#{season.id}']")

      view |> element("form[phx-change=change_season]") |> render_change(%{season: empty.id})
      assert has_element?(view, "#new-game[href='/games/new?season=#{empty.id}']")
    end
  end
end
