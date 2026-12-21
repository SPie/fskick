defmodule FskickWeb.SchnipoLiveTest do
  use FskickWeb.ConnCase

  import Fskick.SchnipoFixtures
  import Phoenix.LiveViewTest

  alias Fskick.Players

  setup do
    unique = System.unique_integer([:positive])
    {:ok, alice} = Players.create_player("Alice-#{unique}")
    {:ok, bob} = Players.create_player("Bob-#{unique}")
    %{alice: alice, bob: bob}
  end

  describe "publicly visible" do
    test "lists the years newest first with only the year and the winners", %{
      conn: conn,
      alice: alice,
      bob: bob
    } do
      old = unique_year()
      new = old + 1
      schnipo_fixture(old, [bob.id, alice.id])
      schnipo_fixture(new, [bob.id])

      {:ok, view, html} = live(conn, ~p"/schnipo")

      assert [^new, ^old] =
               view
               |> render()
               |> LazyHTML.from_fragment()
               |> LazyHTML.query("#winners .year")
               |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim() |> String.to_integer()))

      assert has_element?(view, "#winners a[href='/players/#{alice.id}']", alice.name)
      refute html =~ "#{old}-"
    end

    test "shows the add button to logged-in users only", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schnipo")
      refute has_element?(view, "#new-schnipo")
    end

    test "shows no edit link to anonymous visitors", %{conn: conn, alice: alice} do
      schnipo_fixture(unique_year(), [alice.id])
      {:ok, view, _html} = live(conn, ~p"/schnipo")
      refute has_element?(view, "a[aria-label='Edit Schnipo winners']")
    end
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "shows the add button", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schnipo")
      assert has_element?(view, "#new-schnipo[href='/schnipo/new']")
    end
  end

  describe "logged in, with an entry" do
    setup :register_and_log_in_user

    test "links each card to its edit page", %{conn: conn, alice: alice} do
      year = unique_year()
      schnipo_fixture(year, [alice.id])
      {:ok, view, _html} = live(conn, ~p"/schnipo")

      assert has_element?(
               view,
               "#winners-#{year} a[aria-label='Edit Schnipo winners'][href='/schnipo/#{year}/edit']"
             )
    end
  end

  test "the nav links to Schnipo after Streaks", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/schnipo")
    assert html =~ ~r/Streaks<\/a>\s*<a[^>]*href="\/schnipo"/
  end
end
