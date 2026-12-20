defmodule FskickWeb.SchnipoNewLiveTest do
  use FskickWeb.ConnCase

  import Fskick.SchnipoFixtures
  import Phoenix.LiveViewTest

  alias Fskick.Players

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/schnipo/new")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    setup do
      unique = System.unique_integer([:positive])
      {:ok, alice} = Players.create_player("Alice-#{unique}")
      {:ok, alfred} = Players.create_player("Alfred-#{unique}")
      {:ok, bob} = Players.create_player("Bob-#{unique}")
      %{alice: alice, alfred: alfred, bob: bob}
    end

    defp search(view, query) do
      view |> element("#winners-query") |> render_hook("search", %{"query" => query})
    end

    defp add(view, player) do
      search(view, player.name)

      view
      |> element("#winners-suggestions button[phx-value-id='#{player.id}']")
      |> render_click()
    end

    test "defaults the date to today", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/new")
      assert has_element?(view, "#schnipo_won_on[value='#{Date.utc_today()}']")
    end

    test "suggests matching players, adds by click and Enter, removes",
         %{conn: conn, alice: alice, alfred: alfred, bob: bob} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/new")

      search(view, "al")
      assert has_element?(view, "#winners-suggestions", alice.name)
      assert has_element?(view, "#winners-suggestions", alfred.name)
      refute has_element?(view, "#winners-suggestions", bob.name)

      add(view, alice)
      assert has_element?(view, "#winners-players li", alice.name)
      assert_push_event(view, "player-picker:added", %{id: "winners"})

      # Already chosen players are no longer suggested.
      search(view, "al")
      refute has_element?(view, "#winners-suggestions", alice.name)

      view |> element("#winners-query") |> render_hook("add_top", %{"query" => "al"})
      assert has_element?(view, "#winners-players li", alfred.name)

      view
      |> element("#winners-players button[aria-label='Remove #{alice.name}']")
      |> render_click()

      refute has_element?(view, "#winners-players li", alice.name)
    end

    test "shows the player error only after submitting", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/new")
      refute has_element?(view, "#winners-panel", "needs at least one player")

      view |> form("#schnipo_form") |> render_submit()
      assert has_element?(view, "#winners-panel", "needs at least one player")
    end

    test "rejects a future date", %{conn: conn, alice: alice} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/new")
      add(view, alice)

      html =
        view
        |> form("#schnipo_form",
          schnipo: %{won_on: Date.to_iso8601(Date.add(Date.utc_today(), 1))}
        )
        |> render_change()

      assert html =~ "can&#39;t be in the future"
    end

    test "saves the winners and shows them on the list", %{conn: conn, alice: alice} do
      year = unique_year()
      {:ok, view, _html} = live(conn, ~p"/schnipo/new")
      add(view, alice)

      view
      |> form("#schnipo_form", schnipo: %{won_on: "#{year}-12-24"})
      |> render_submit()

      assert_redirect(view, ~p"/schnipo")

      {:ok, list, _html} = live(conn, ~p"/schnipo")
      assert has_element?(list, "#winners .year", "#{year}")
      assert has_element?(list, "#winners", alice.name)
    end

    test "rejects a second entry for the same year", %{conn: conn, alice: alice, bob: bob} do
      year = unique_year()
      schnipo_fixture(year, [bob.id])

      {:ok, view, _html} = live(conn, ~p"/schnipo/new")
      add(view, alice)

      html =
        view
        |> form("#schnipo_form", schnipo: %{won_on: "#{year}-12-24"})
        |> render_submit()

      assert html =~ "year already has a winner entry"
    end
  end
end
