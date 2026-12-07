defmodule FskickWeb.SeasonNewLiveTest do
  use FskickWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Fskick.Seasons

  defp field_error?(view, message) do
    has_element?(view, "#season_form label[for='season_name'] ~ p", message)
  end

  test "redirects anonymous visitors to log in", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/users/log-in"}}} = live(conn, ~p"/seasons/new")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "shows a taken name while typing", %{conn: conn} do
      {:ok, _} = Seasons.create_season("2026")
      {:ok, view, _html} = live(conn, ~p"/seasons/new")

      view |> form("#season_form", season: %{name: "2026"}) |> render_change()

      assert field_error?(view, "has already been taken")
    end

    test "rejects a blank name on submit", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/seasons/new")

      view |> form("#season_form", season: %{name: "  "}) |> render_submit()

      assert field_error?(view, "can't be blank")
    end

    test "leaves the activation unchecked and names no season when none is active", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/seasons/new")

      refute has_element?(view, "#season_activate[checked]")
      assert has_element?(view, "#activate-hint", "New games are recorded in the active season.")
      refute has_element?(view, "#activate-hint", "This replaces")
    end

    test "names the season an activation would replace", %{conn: conn} do
      {:ok, _} = Seasons.create_season("2025", activate: true)
      {:ok, view, _html} = live(conn, ~p"/seasons/new")

      assert has_element?(view, "#activate-hint", "This replaces 2025.")
    end

    test "creates an inactive season and shows it selected on the home page", %{conn: conn} do
      {:ok, _} = Seasons.create_season("2025", activate: true)
      {:ok, view, _html} = live(conn, ~p"/seasons/new")

      result = view |> form("#season_form", season: %{name: " 2026 "}) |> render_submit()

      season = Seasons.get_season_by_name("2026")
      refute season.active
      assert Seasons.get_active_season().name == "2025"

      {:ok, home, html} = follow_redirect(result, conn, ~p"/?season=#{season.id}")
      assert html =~ "Season created."
      assert has_element?(home, "option[selected]", "2026")
    end

    test "creates and activates the season, deactivating the previous one", %{conn: conn} do
      {:ok, previous} = Seasons.create_season("2025", activate: true)
      {:ok, view, _html} = live(conn, ~p"/seasons/new")

      result =
        view
        |> form("#season_form", season: %{name: "2026", activate: true})
        |> render_submit()

      season = Seasons.get_season_by_name("2026")
      assert season.active
      assert Seasons.get_active_season().id == season.id
      refute Seasons.get_season_by_name(previous.name).active

      assert {:ok, _home, _html} = follow_redirect(result, conn, ~p"/?season=#{season.id}")
    end
  end
end
