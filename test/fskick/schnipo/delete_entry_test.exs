defmodule Fskick.Schnipo.DeleteEntryTest do
  use Fskick.DataCase, async: false

  import Fskick.SchnipoFixtures
  import Fskick.UsersFixtures

  alias Fskick.Players
  alias Fskick.Schnipo
  alias Fskick.Users.Scope

  setup do
    {:ok, alice} = Players.create_player("Alice-#{System.unique_integer([:positive])}")
    year = unique_year()
    schnipo_fixture(year, [alice.id])
    %{scope: Scope.for_user(user_fixture()), alice: alice, year: year}
  end

  test "removes the entry and the player's win", %{scope: scope, alice: alice, year: year} do
    assert Schnipo.list_player_wins(alice.id) == [year]

    assert {:ok, :deleted} = Schnipo.delete_entry(scope, year)

    assert Schnipo.get_winners_for_edit(year) == nil
    assert Schnipo.list_player_wins(alice.id) == []
    refute Enum.any?(Schnipo.list_winners(), &(&1.year == year))
  end

  test "reports an entry that is already deleted", %{scope: scope, year: year} do
    assert {:ok, :deleted} = Schnipo.delete_entry(scope, year)
    assert {:error, :not_found} = Schnipo.delete_entry(scope, year)
  end

  test "the year can be recorded again", %{scope: scope, alice: alice, year: year} do
    assert {:ok, :deleted} = Schnipo.delete_entry(scope, year)

    schnipo_fixture(year, [alice.id])

    assert Schnipo.list_player_wins(alice.id) == [year]
  end
end
