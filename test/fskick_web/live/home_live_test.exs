defmodule FskickWeb.HomeLiveTest do
  use FskickWeb.ConnCase
  import Phoenix.LiveViewTest

  test "renders the home shell with FSKick and Imprint", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")
    assert html =~ "FSKick"
    assert has_element?(view, "a", "Imprint")
  end

  test "renders the seasons table column headers", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Pos"
    assert html =~ "Player"
    assert html =~ "Points"
    assert html =~ "Wins"
    assert html =~ "Games"
    assert html =~ "Win Ratio"
  end

  test "hides the new-season button from anonymous visitors", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    refute has_element?(view, "#new-season")
  end

  test "opens on the active season unless ?season= names another", %{conn: conn} do
    {:ok, other} = Fskick.Seasons.create_season("2025")
    {:ok, _} = Fskick.Seasons.create_season("2026", activate: true)

    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "option[selected]", "2026")

    {:ok, view, _html} = live(conn, ~p"/?season=#{other.id}")
    assert has_element?(view, "option[selected]", "2025")

    {:ok, view, _html} = live(conn, ~p"/?season=nonsense")
    assert has_element?(view, "option[selected]", "2026")
  end

  test "hides the edit-season button from anonymous visitors", %{conn: conn} do
    {:ok, _} = Fskick.Seasons.create_season("2026")
    {:ok, view, _html} = live(conn, ~p"/")
    refute has_element?(view, "#edit-season")
  end

  test "marks the active season in the dropdown", %{conn: conn} do
    {:ok, other} = Fskick.Seasons.create_season("2025")
    {:ok, _} = Fskick.Seasons.create_season("2026", activate: true)

    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "option[selected]", "2026 ●")
    refute has_element?(view, "option", "2025 ●")

    view |> element("form[phx-change=change_season]") |> render_change(%{season: other.id})
    assert has_element?(view, "option[selected]", "2025")
    assert has_element?(view, "option:not([selected])", "2026 ●")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "links to the edit form of the selected season", %{conn: conn} do
      {:ok, other} = Fskick.Seasons.create_season("2025")
      {:ok, active} = Fskick.Seasons.create_season("2026", activate: true)

      {:ok, view, _html} = live(conn, ~p"/")
      assert has_element?(view, "#edit-season[href='/seasons/#{active.id}/edit']")

      view |> element("form[phx-change=change_season]") |> render_change(%{season: other.id})
      assert has_element?(view, "#edit-season[href='/seasons/#{other.id}/edit']")
    end

    test "shows no edit button when no seasons exist", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      refute has_element?(view, "#edit-season")
    end

    test "links to the new-season form", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")
      assert has_element?(view, "#new-season[href='/seasons/new']")
    end
  end
end
