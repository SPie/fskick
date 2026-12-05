defmodule Fskick.Users.Commands.ChangeUserTest do
  use Fskick.DataCase

  import Fskick.UsersFixtures

  alias Fskick.Users.Commands.ChangeUser

  defp attrs(overrides) do
    Map.merge(
      %{
        user_id: Ecto.UUID.generate(),
        email: "new@example.com",
        changed_by: Ecto.UUID.generate()
      },
      overrides
    )
  end

  describe "new/1" do
    test "returns a command with a normalised email" do
      %{user_id: id, changed_by: actor} = valid = attrs(%{email: "  New@Example.COM "})

      assert {:ok, %ChangeUser{user_id: ^id, email: "new@example.com", changed_by: ^actor}} =
               ChangeUser.new(valid)
    end

    test "requires user_id and changed_by" do
      assert {:error, changeset} = ChangeUser.new(%{email: "new@example.com"})
      assert "can't be blank" in errors_on(changeset).user_id
      assert "can't be blank" in errors_on(changeset).changed_by
    end

    test "rejects a blank email" do
      for email <- [nil, "", "   "] do
        assert {:error, changeset} = ChangeUser.new(attrs(%{email: email}))
        assert "can't be blank" in errors_on(changeset).email
      end
    end

    test "rejects a malformed email" do
      assert {:error, changeset} = ChangeUser.new(attrs(%{email: "not-an-email"}))
      assert "must be a valid email" in errors_on(changeset).email
    end

    test "rejects an email taken by another user" do
      user_fixture(%{email: "taken@example.com"})

      assert {:error, changeset} = ChangeUser.new(attrs(%{email: "Taken@example.com"}))
      assert "has already been taken" in errors_on(changeset).email
    end

    test "does not treat the user's own email as taken" do
      user = user_fixture(%{email: "alice@example.com"})

      assert {:ok, %ChangeUser{}} =
               ChangeUser.new(attrs(%{user_id: user.id, email: "alice@example.com"}))
    end
  end
end
