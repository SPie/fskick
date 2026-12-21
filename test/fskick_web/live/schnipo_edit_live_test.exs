defmodule FskickWeb.SchnipoEditLiveTest do
  use FskickWeb.ConnCase

  import Fskick.SchnipoFixtures
  import Phoenix.LiveViewTest

  alias Fskick.Players
  alias Fskick.Repo
  alias Fskick.Schnipo
  alias Fskick.Schnipo.Winners

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/schnipo/2020/edit")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    setup do
      unique = System.unique_integer([:positive])
      {:ok, alice} = Players.create_player("Alice-#{unique}")
      {:ok, bob} = Players.create_player("Bob-#{unique}")
      year = unique_year()
      schnipo_fixture(year, [alice.id])
      %{alice: alice, bob: bob, year: year}
    end

    defp winner_ids(year) do
      year |> Schnipo.get_winners_for_edit() |> Map.fetch!(:players) |> Enum.map(& &1.id)
    end

    test "shows the year, the date and the current winners", ctx do
      %{conn: conn, alice: alice, year: year} = ctx
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      assert has_element?(view, "#schnipo-year", "#{year}")

      assert has_element?(
               view,
               "#schnipo_form input[name='schnipo[won_on]'][value='#{year}-01-01']"
             )

      assert has_element?(view, "#winners-players li", alice.name)
    end

    test "asks for confirmation, and cancelling keeps the entry", %{conn: conn, year: year} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      refute has_element?(view, "#confirm-delete")
      view |> element("#delete-schnipo") |> render_click()
      assert has_element?(view, "#confirm-delete")

      view |> element("#cancel-delete") |> render_click()
      refute has_element?(view, "#confirm-delete")
      assert Repo.get(Winners, year)
    end

    test "deletes the entry after confirmation", %{conn: conn, year: year} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      view |> element("#delete-schnipo") |> render_click()
      view |> element("#confirm-delete-button") |> render_click()

      assert_redirect(view, ~p"/schnipo")
      assert Repo.get(Winners, year) == nil
    end

    test "changes the date", %{conn: conn, year: year, alice: alice} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      view |> form("#schnipo_form", schnipo: %{won_on: "#{year}-12-24"}) |> render_submit()

      assert_redirect(view, ~p"/schnipo")
      assert Repo.get(Winners, year).won_on == Date.new!(year, 12, 24)
      assert winner_ids(year) == [alice.id]
    end

    test "removes and adds winners", %{conn: conn, year: year, alice: alice, bob: bob} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      view
      |> element("#winners-players button[aria-label='Remove #{alice.name}']")
      |> render_click()

      view |> element("#winners-query") |> render_hook("search", %{"query" => bob.name})

      view
      |> element("#winners-suggestions button[phx-value-id='#{bob.id}']")
      |> render_click()

      view |> form("#schnipo_form") |> render_submit()
      assert_redirect(view, ~p"/schnipo")

      assert winner_ids(year) == [bob.id]
    end

    test "leaves the entry alone when nothing changed", %{conn: conn, year: year, alice: alice} do
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      view |> form("#schnipo_form") |> render_submit()

      assert_redirect(view, ~p"/schnipo")
      assert winner_ids(year) == [alice.id]
    end

    test "shows errors after submitting and keeps the entry", ctx do
      %{conn: conn, year: year, alice: alice} = ctx
      {:ok, view, _html} = live(conn, ~p"/schnipo/#{year}/edit")

      view
      |> element("#winners-players button[aria-label='Remove #{alice.name}']")
      |> render_click()

      refute has_element?(view, "#winners-panel", "needs at least one player")
      view |> form("#schnipo_form") |> render_submit()
      assert has_element?(view, "#winners-panel", "needs at least one player")

      view |> form("#schnipo_form", schnipo: %{won_on: "#{year + 1}-01-01"}) |> render_change()
      assert has_element?(view, "#schnipo_form", "must be in #{year}")

      assert winner_ids(year) == [alice.id]
    end

    test "redirects when the entry does not exist", %{conn: conn, year: year} do
      assert {:error, {:live_redirect, %{to: "/schnipo"}}} =
               live(conn, ~p"/schnipo/#{year + 5000}/edit")
    end
  end
end
