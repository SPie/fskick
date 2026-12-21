defmodule Fskick.Schnipo.Commands.ChangeSchnipoEntryTest do
  use Fskick.DataCase, async: true

  alias Fskick.Schnipo.Commands.ChangeSchnipoEntry
  alias Fskick.Schnipo.Winners

  @entry %Winners{year: 2025, won_on: ~D[2025-12-25]}

  test "builds the command with the year of the entry and the editor" do
    editor = Ecto.UUID.generate()
    attrs = %{won_on: ~D[2025-12-24], player_ids: [Ecto.UUID.generate()]}

    assert {:ok, %ChangeSchnipoEntry{year: 2025, won_on: ~D[2025-12-24], changed_by: ^editor}} =
             ChangeSchnipoEntry.new(@entry, attrs, editor)
  end

  test "never takes the year from input" do
    assert {:ok, %{year: 2025}} =
             ChangeSchnipoEntry.new(@entry, %{
               "year" => 1999,
               "won_on" => "2025-12-25",
               "player_ids" => [Ecto.UUID.generate()]
             })
  end

  test "requires a date and at least one winner" do
    assert {:error, changeset} = ChangeSchnipoEntry.new(@entry, %{})

    assert %{won_on: ["can't be blank"], player_ids: ["needs at least one player"]} =
             errors_on(changeset)

    assert {:error, changeset} =
             ChangeSchnipoEntry.new(@entry, %{won_on: ~D[2025-12-25], player_ids: []})

    assert "needs at least one player" in errors_on(changeset).player_ids
  end

  test "rejects duplicate winners" do
    id = Ecto.UUID.generate()

    assert {:error, changeset} =
             ChangeSchnipoEntry.new(@entry, %{won_on: ~D[2025-12-25], player_ids: [id, id]})

    assert "contains duplicate players" in errors_on(changeset).player_ids
  end

  test "keeps the date in the entry's year" do
    assert {:error, changeset} =
             ChangeSchnipoEntry.new(@entry, %{
               won_on: ~D[2026-01-01],
               player_ids: [Ecto.UUID.generate()]
             })

    assert "must be in 2025" in errors_on(changeset).won_on
  end
end
