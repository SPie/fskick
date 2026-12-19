defmodule Fskick.Schnipo.Commands.RecordWinnersTest do
  use Fskick.DataCase, async: true

  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Schnipo.Winners

  describe "new/1" do
    test "derives the year from the date" do
      id = Ecto.UUID.generate()

      assert {:ok, %RecordWinners{year: 2025, won_on: ~D[2025-12-25], player_ids: [^id]}} =
               RecordWinners.new(%{won_on: ~D[2025-12-25], player_ids: [id]})
    end

    test "requires the date" do
      assert {:error, changeset} = RecordWinners.new(%{player_ids: [Ecto.UUID.generate()]})
      assert "can't be blank" in errors_on(changeset).won_on
    end

    test "requires at least one player" do
      assert {:error, changeset} = RecordWinners.new(%{won_on: ~D[2025-12-25], player_ids: []})
      assert "needs at least one player" in errors_on(changeset).player_ids

      assert {:error, changeset} = RecordWinners.new(%{won_on: ~D[2025-12-25]})
      assert "needs at least one player" in errors_on(changeset).player_ids
    end

    test "rejects duplicate players" do
      id = Ecto.UUID.generate()

      assert {:error, changeset} =
               RecordWinners.new(%{won_on: ~D[2025-12-25], player_ids: [id, id]})

      assert "contains duplicate players" in errors_on(changeset).player_ids
    end

    test "rejects a year that already has an entry in the read model" do
      Repo.insert!(%Winners{
        year: 2024,
        won_on: ~D[2024-12-25],
        player_ids: [],
        created_at: DateTime.utc_now()
      })

      assert {:error, changeset} =
               RecordWinners.new(%{won_on: ~D[2024-01-01], player_ids: [Ecto.UUID.generate()]})

      assert "year already has a winner entry" in errors_on(changeset).won_on
    end
  end
end
