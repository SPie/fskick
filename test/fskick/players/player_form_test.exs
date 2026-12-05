defmodule Fskick.Players.PlayerFormTest do
  use Fskick.DataCase

  import Fskick.UsersFixtures

  alias Fskick.Players
  alias Fskick.Players.Commands.ChangePlayer
  alias Fskick.Players.PlayerForm
  alias Fskick.Users.Commands.ChangeUser

  setup do
    user = user_fixture(%{email: "alice@example.com", player_name: "Alice"})
    %{player: Players.get_player_with_user(user.player_id), actor: Ecto.UUID.generate()}
  end

  defp params(overrides \\ %{}) do
    Map.merge(%{"name" => "Alice", "email" => "alice@example.com"}, overrides)
  end

  defp lone_player() do
    Players.get_player_with_user(player_fixture("Bob").id)
  end

  describe "changeset/2" do
    test "defaults to the current name and email", %{player: player} do
      changeset = PlayerForm.changeset(player)

      assert get_field(changeset, :name) == "Alice"
      assert get_field(changeset, :email) == "alice@example.com"
    end
  end

  describe "commands/3" do
    test "builds nothing when nothing changed", %{player: player, actor: actor} do
      assert {:ok, []} = PlayerForm.commands(player, params(), actor)
      assert {:ok, []} = PlayerForm.commands(player, %{}, actor)
    end

    test "compares after normalisation", %{player: player, actor: actor} do
      params = params(%{"name" => " Alice ", "email" => " ALICE@example.com "})

      assert {:ok, []} = PlayerForm.commands(player, params, actor)
    end

    test "builds ChangePlayer for a new name", %{player: player, actor: actor} do
      player_id = player.id

      assert {:ok, [%ChangePlayer{player_id: ^player_id, name: "Alicia", changed_by: ^actor}]} =
               PlayerForm.commands(player, params(%{"name" => "Alicia"}), actor)
    end

    test "builds ChangeUser for a new email", %{player: player, actor: actor} do
      user_id = player.user.id

      assert {:ok, [%ChangeUser{user_id: ^user_id, email: "new@example.com", changed_by: ^actor}]} =
               PlayerForm.commands(player, params(%{"email" => "new@example.com"}), actor)
    end

    test "builds both in order", %{player: player, actor: actor} do
      params = params(%{"name" => "Alicia", "email" => "new@example.com"})

      assert {:ok, [%ChangePlayer{}, %ChangeUser{}]} = PlayerForm.commands(player, params, actor)
    end

    test "rejects a blank name and a blank email", %{player: player, actor: actor} do
      params = params(%{"name" => " ", "email" => ""})

      assert {:error, changeset} = PlayerForm.commands(player, params, actor)
      assert "can't be blank" in errors_on(changeset).name
      assert "can't be blank" in errors_on(changeset).email
    end

    test "rejects a taken name and a taken email", %{player: player, actor: actor} do
      user_fixture(%{email: "taken@example.com", player_name: "Taken"})
      params = params(%{"name" => "Taken", "email" => "taken@example.com"})

      assert {:error, changeset} = PlayerForm.commands(player, params, actor)
      assert "has already been taken" in errors_on(changeset).name
      assert "has already been taken" in errors_on(changeset).email
    end

    test "ignores the email of a player without a user", %{actor: actor} do
      player = lone_player()

      assert {:ok, []} = PlayerForm.commands(player, %{"name" => "Bob", "email" => ""}, actor)

      assert {:ok, [%ChangePlayer{}]} =
               PlayerForm.commands(
                 player,
                 %{"name" => "Robert", "email" => "x@example.com"},
                 actor
               )
    end
  end

  describe "validate/3" do
    test "a valid change has no errors", %{player: player, actor: actor} do
      changeset = PlayerForm.validate(player, params(%{"name" => "Alicia"}), actor)

      assert changeset.valid?
      assert changeset.action == :validate
    end

    test "shows the errors of an invalid change", %{player: player, actor: actor} do
      changeset = PlayerForm.validate(player, params(%{"name" => ""}), actor)

      assert changeset.action == :validate
      assert "can't be blank" in errors_on(changeset).name
    end
  end
end
