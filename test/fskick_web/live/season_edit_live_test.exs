defmodule FskickWeb.SeasonEditLiveTest do
  use FskickWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Fskick.Seasons

  defp field_error?(view, message) do
    has_element?(view, "#season_form label[for='season_name'] ~ p", message)
  end

  test "redirects anonymous visitors to log in", %{conn: conn} do
    {:ok, season} = Seasons.create_season("2026")

    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/seasons/#{season.id}/edit")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "sends unknown seasons back to the seasons page", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/"}}} =
               live(conn, ~p"/seasons/#{Ecto.UUID.generate()}/edit")

      assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, ~p"/seasons/nonsense/edit")
    end

    test "prefills the name and offers activation for an inactive season", %{conn: conn} do
      {:ok, _} = Seasons.create_season("2025", activate: true)
      {:ok, season} = Seasons.create_season("2026")

      {:ok, view, _html} = live(conn, ~p"/seasons/#{season.id}/edit")

      assert has_element?(view, "#season_name[value='2026']")
      assert has_element?(view, "#season_activate")
      refute has_element?(view, "#season_activate[checked]")
      assert has_element?(view, "#activate-hint", "This replaces 2025.")
      refute has_element?(view, "#active-note")
    end

    test "offers no activation for the active season", %{conn: conn} do
      {:ok, season} = Seasons.create_season("2026", activate: true)

      {:ok, view, _html} = live(conn, ~p"/seasons/#{season.id}/edit")

      refute has_element?(view, "#season_activate")
      assert has_element?(view, "#active-note")
    end

    test "shows a taken name while typing but accepts its own", %{conn: conn} do
      {:ok, _} = Seasons.create_season("2025")
      {:ok, season} = Seasons.create_season("2026")
      {:ok, view, _html} = live(conn, ~p"/seasons/#{season.id}/edit")

      view |> form("#season_form", season: %{name: "2025"}) |> render_change()
      assert field_error?(view, "has already been taken")

      view |> form("#season_form", season: %{name: "2026"}) |> render_change()
      refute field_error?(view, "has already been taken")
    end

    test "rejects a blank name on submit", %{conn: conn} do
      {:ok, season} = Seasons.create_season("2026")
      {:ok, view, _html} = live(conn, ~p"/seasons/#{season.id}/edit")

      view |> form("#season_form", season: %{name: "  "}) |> render_submit()

      assert field_error?(view, "can't be blank")
      assert Seasons.get_season(season.id).name == "2026"
    end

    test "renames the season and shows it selected on the seasons page", %{conn: conn} do
      {:ok, season} = Seasons.create_season("2026")
      {:ok, view, _html} = live(conn, ~p"/seasons/#{season.id}/edit")

      result = view |> form("#season_form", season: %{name: " Spring 2026 "}) |> render_submit()

      assert %{name: "Spring 2026", active: false} = Seasons.get_season(season.id)

      {:ok, home, html} = follow_redirect(result, conn, ~p"/?season=#{season.id}")
      assert html =~ "Season updated."
      assert has_element?(home, "option[selected]", "Spring 2026")
    end

    test "activates the season, deactivating the previous one", %{conn: conn} do
      {:ok, previous} = Seasons.create_season("2025", activate: true)
      {:ok, season} = Seasons.create_season("2026")
      {:ok, view, _html} = live(conn, ~p"/seasons/#{season.id}/edit")

      result =
        view
        |> form("#season_form", season: %{name: "2026", activate: true})
        |> render_submit()

      assert Seasons.get_active_season().id == season.id
      refute Seasons.get_season(previous.id).active

      {:ok, home, _html} = follow_redirect(result, conn, ~p"/?season=#{season.id}")
      assert has_element?(home, "option[selected]", "2026 ●")
    end
  end
end
