defmodule FskickWeb.PlayerEditLiveTest do
  use FskickWeb.ConnCase

  import Fskick.UsersFixtures
  import Phoenix.LiveViewTest

  defp field_error?(view, field, message) do
    has_element?(view, "#player_form label[for='player_#{field}'] ~ p", message)
  end

  test "redirects anonymous visitors to log in", %{conn: conn} do
    player = player_fixture()

    assert {:error, {:redirect, %{to: "/users/log-in"}}} =
             live(conn, ~p"/players/#{player.id}/edit")
  end

  describe "logged in" do
    setup :register_and_log_in_user

    test "redirects to /players for an unknown player", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/players"}}} =
               live(conn, ~p"/players/#{Ecto.UUID.generate()}/edit")
    end

    test "has no email field for a player without a user", %{conn: conn} do
      player = player_fixture()
      {:ok, view, _html} = live(conn, ~p"/players/#{player.id}/edit")

      assert has_element?(view, "#player_name")
      refute has_element?(view, "#player_email")
    end

    test "renames a player and shows its page", %{conn: conn} do
      player = player_fixture("Bob")
      {:ok, view, _html} = live(conn, ~p"/players/#{player.id}/edit")

      result = view |> form("#player_form", player: %{name: " Robert "}) |> render_submit()

      {:ok, detail, html} = follow_redirect(result, conn, ~p"/players/#{player.id}")
      assert html =~ "Player updated."
      assert has_element?(detail, "h2", "Robert")
    end

    test "changes another user's email", %{conn: conn} do
      other = user_fixture(%{email: "other@example.com"})
      {:ok, view, _html} = live(conn, ~p"/players/#{other.player_id}/edit")

      assert has_element?(view, "#player_email[value='other@example.com']")

      result =
        view |> form("#player_form", player: %{email: "changed@example.com"}) |> render_submit()

      {:ok, detail, _html} = follow_redirect(result, conn, ~p"/players/#{other.player_id}")
      assert has_element?(detail, "#player-email", "changed@example.com")
    end

    test "rejects a blank name and a blank email", %{conn: conn} do
      other = user_fixture()
      {:ok, view, _html} = live(conn, ~p"/players/#{other.player_id}/edit")

      view |> form("#player_form", player: %{name: " ", email: ""}) |> render_submit()

      assert field_error?(view, "name", "can't be blank")
      assert field_error?(view, "email", "can't be blank")
    end

    test "rejects a taken name and a taken email on submit", %{conn: conn, user: user} do
      other = user_fixture()
      {:ok, view, _html} = live(conn, ~p"/players/#{other.player_id}/edit")

      view
      |> form("#player_form", player: %{name: user.player.name, email: user.email})
      |> render_submit()

      assert field_error?(view, "name", "has already been taken")
      assert field_error?(view, "email", "has already been taken")
    end

    test "shows a taken name while typing", %{conn: conn} do
      player_fixture("Taken")
      player = player_fixture()
      {:ok, view, _html} = live(conn, ~p"/players/#{player.id}/edit")

      view |> form("#player_form", player: %{name: "Taken"}) |> render_change()

      assert field_error?(view, "name", "has already been taken")
    end
  end
end
