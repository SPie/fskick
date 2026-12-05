defmodule Fskick.Players.Commands.ChangePlayerTest do
  use Fskick.DataCase, async: true

  alias Fskick.Players.Commands.ChangePlayer
  alias Fskick.Players.Player

  defp insert_player(name) do
    Repo.insert!(%Player{id: Ecto.UUID.generate(), name: name, created_at: DateTime.utc_now()})
  end

  defp attrs(overrides) do
    Map.merge(
      %{player_id: Ecto.UUID.generate(), name: "Alice", changed_by: Ecto.UUID.generate()},
      overrides
    )
  end

  describe "new/1" do
    test "returns a command with valid attrs" do
      %{player_id: id, changed_by: actor} = valid = attrs(%{})

      assert {:ok, %ChangePlayer{player_id: ^id, name: "Alice", changed_by: ^actor}} =
               ChangePlayer.new(valid)
    end

    test "trims surrounding whitespace from name" do
      assert {:ok, %ChangePlayer{name: "Alice"}} = ChangePlayer.new(attrs(%{name: "  Alice  "}))
    end

    test "requires player_id and changed_by" do
      assert {:error, changeset} = ChangePlayer.new(%{name: "Alice"})
      assert "can't be blank" in errors_on(changeset).player_id
      assert "can't be blank" in errors_on(changeset).changed_by
    end

    test "rejects a blank name" do
      for name <- [nil, "", "   "] do
        assert {:error, changeset} = ChangePlayer.new(attrs(%{name: name}))
        assert "can't be blank" in errors_on(changeset).name
      end
    end

    test "rejects a name over 50 characters" do
      assert {:error, changeset} = ChangePlayer.new(attrs(%{name: String.duplicate("a", 51)}))
      assert errors_on(changeset).name != []
    end

    test "rejects a name taken by another player" do
      insert_player("Alice")

      assert {:error, changeset} = ChangePlayer.new(attrs(%{name: " Alice "}))
      assert "has already been taken" in errors_on(changeset).name
    end

    test "does not treat the player's own name as taken" do
      player = insert_player("Alice")

      assert {:ok, %ChangePlayer{}} = ChangePlayer.new(attrs(%{player_id: player.id}))
    end
  end
end
