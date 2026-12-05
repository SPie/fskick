defmodule Fskick.Players.UpdatePlayerTest do
  use Fskick.DataCase

  import Fskick.UsersFixtures

  alias Fskick.Players
  alias Fskick.Players.Events.PlayerChanged
  alias Fskick.Users
  alias Fskick.Users.Events.UserChanged
  alias Fskick.Users.Scope

  setup do
    actor = user_fixture()
    %{scope: Scope.for_user(actor), actor_id: actor.id}
  end

  defp edit_events(player) do
    streams = ["player-#{player.id}" | if(player.user, do: ["user-#{player.user.id}"], else: [])]

    streams
    |> Enum.flat_map(&Commanded.EventStore.stream_forward(Fskick.App, &1))
    |> Enum.map(& &1.data)
    |> Enum.filter(&match?(%mod{} when mod in [PlayerChanged, UserChanged], &1))
  end

  describe "update_player/3" do
    test "changes name and email, recording who did it", %{scope: scope, actor_id: actor_id} do
      user = user_fixture(%{player_name: "Alice"})

      assert {:ok, player} =
               Players.update_player(scope, user.player_id, %{
                 "name" => "Alicia",
                 "email" => "New@Example.com"
               })

      assert player.name == "Alicia"
      assert player.user.email == "new@example.com"
      assert Users.get_user(user.id).email == "new@example.com"

      assert [
               %PlayerChanged{name: "Alicia", changed_by: ^actor_id},
               %UserChanged{email: "new@example.com", changed_by: ^actor_id}
             ] = edit_events(player)
    end

    test "dispatches nothing when nothing changed", %{scope: scope} do
      user = user_fixture(%{player_name: "Alice"})

      assert {:ok, player} =
               Players.update_player(scope, user.player_id, %{
                 "name" => "Alice",
                 "email" => user.email
               })

      assert edit_events(player) == []
    end

    test "never touches a user for a player without one", %{scope: scope} do
      player = player_fixture("Bob")

      assert {:ok, updated} =
               Players.update_player(scope, player.id, %{
                 "name" => "Robert",
                 "email" => "crafted@example.com"
               })

      assert updated.name == "Robert"
      assert updated.user == nil
      assert [%PlayerChanged{}] = edit_events(updated)
    end

    test "returns the changeset for invalid input", %{scope: scope} do
      user = user_fixture()

      assert {:error, %Ecto.Changeset{} = changeset} =
               Players.update_player(scope, user.player_id, %{"name" => "", "email" => ""})

      assert "can't be blank" in errors_on(changeset).name
      assert "can't be blank" in errors_on(changeset).email
    end

    test "returns :not_found for an unknown player", %{scope: scope} do
      assert {:error, :not_found} =
               Players.update_player(scope, Ecto.UUID.generate(), %{"name" => "X"})
    end
  end
end
