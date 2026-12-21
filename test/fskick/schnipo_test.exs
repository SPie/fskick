defmodule Fskick.SchnipoTest do
  use Fskick.DataCase, async: false

  import Fskick.SchnipoFixtures
  import Fskick.UsersFixtures

  alias Fskick.Players
  alias Fskick.Schnipo
  alias Fskick.Users.Scope

  setup do
    {:ok, alice} = Players.create_player("Alice #{System.unique_integer([:positive])}")
    {:ok, bob} = Players.create_player("Bob #{System.unique_integer([:positive])}")
    %{alice: alice, bob: bob, scope: Scope.for_user(user_fixture())}
  end

  defp attrs(year, ids), do: %{"won_on" => "#{year}-12-24", "player_ids" => ids}

  describe "record_winners/3" do
    test "records and projects the entry", %{scope: scope, alice: alice, bob: bob} do
      year = unique_year()

      assert {:ok, entry} =
               Schnipo.record_winners(scope, attrs(year, [alice.id, bob.id]))

      assert entry.year == year
      assert entry.won_on == Date.new!(year, 12, 24)

      assert [alice.id, bob.id] |> Enum.sort() ==
               entry
               |> Repo.preload(:players)
               |> Map.fetch!(:players)
               |> Enum.map(& &1.id)
               |> Enum.sort()
    end

    test "rejects a year that already has an entry", %{scope: scope, alice: alice, bob: bob} do
      year = unique_year()
      {:ok, _} = Schnipo.record_winners(scope, attrs(year, [alice.id]))

      assert {:error, changeset} = Schnipo.record_winners(scope, attrs(year, [bob.id]))
      assert "year already has a winner entry" in errors_on(changeset).won_on
    end

    test "reports a year the aggregate has but the read model lacks", %{
      scope: scope,
      alice: alice
    } do
      year = unique_year()
      {:ok, _} = Schnipo.record_winners(scope, attrs(year, [alice.id]))
      Repo.delete_all(Fskick.Schnipo.Winners)

      assert {:error, changeset} = Schnipo.record_winners(scope, attrs(year, [alice.id]))
      assert "year already has a winner entry" in errors_on(changeset).won_on
    end

    test "rejects a future date", %{scope: scope, alice: alice} do
      today = ~D[2026-12-20]

      assert {:error, changeset} =
               Schnipo.record_winners(
                 scope,
                 %{"won_on" => "2026-12-21", "player_ids" => [alice.id]},
                 today
               )

      assert "can't be in the future" in errors_on(changeset).won_on
    end

    test "rejects unknown players and an empty list", %{scope: scope, alice: alice} do
      year = unique_year()

      assert {:error, changeset} =
               Schnipo.record_winners(scope, attrs(year, [Ecto.UUID.generate()]))

      assert "contains unknown players" in errors_on(changeset).player_ids

      assert {:error, changeset} = Schnipo.record_winners(scope, attrs(year, []))
      assert "needs at least one player" in errors_on(changeset).player_ids

      # Nothing was recorded, so the year is still free.
      assert {:ok, _} = Schnipo.record_winners(scope, attrs(year, [alice.id]))
    end
  end

  describe "list_winners/0" do
    test "lists newest year first with winners sorted by name", %{alice: alice, bob: bob} do
      old = unique_year()
      new = old + 1
      schnipo_fixture(old, [bob.id, alice.id])
      schnipo_fixture(new, [bob.id])

      winners = Schnipo.list_winners()

      assert [{^new, [bob_id]}, {^old, [alice_id, bob_id2]}] =
               Enum.map(winners, &{&1.year, Enum.map(&1.players, fn p -> p.id end)})

      assert {bob_id, alice_id, bob_id2} == {bob.id, alice.id, bob.id}
    end
  end

  describe "update_winners/4" do
    setup %{scope: scope, alice: alice, bob: bob} do
      year = unique_year()
      {:ok, _} = Schnipo.record_winners(scope, attrs(year, [alice.id]))
      %{year: year, entry: Schnipo.get_winners_for_edit(year), bob: bob}
    end

    defp winner_ids(year) do
      year |> Schnipo.get_winners_for_edit() |> Map.fetch!(:players) |> Enum.map(& &1.id)
    end

    test "changes the date", %{scope: scope, year: year, entry: entry, alice: alice} do
      assert {:ok, _} =
               Schnipo.update_winners(scope, entry, %{
                 "won_on" => "#{year}-12-01",
                 "player_ids" => [alice.id]
               })

      assert Repo.get(Fskick.Schnipo.Winners, year).won_on == Date.new!(year, 12, 1)
      assert winner_ids(year) == [alice.id]
    end

    test "adds and removes winners", ctx do
      %{scope: scope, year: year, entry: entry, bob: bob} = ctx

      assert {:ok, _} = Schnipo.update_winners(scope, entry, attrs(year, [bob.id]))

      assert winner_ids(year) == [bob.id]
      assert Repo.get(Fskick.Schnipo.Winners, year).won_on == Date.new!(year, 12, 24)
    end

    test "dispatches nothing when nothing changed", ctx do
      %{scope: scope, year: year, entry: entry, alice: alice} = ctx

      assert {:ok, :unchanged} = Schnipo.update_winners(scope, entry, attrs(year, [alice.id]))
    end

    test "rejects another year, the future, unknown players and no winners", ctx do
      %{scope: scope, year: year, entry: entry, alice: alice} = ctx

      assert {:error, changeset} =
               Schnipo.update_winners(scope, entry, %{
                 "won_on" => "#{year + 1}-01-01",
                 "player_ids" => [alice.id]
               })

      assert "must be in #{year}" in errors_on(changeset).won_on

      assert {:error, changeset} =
               Schnipo.update_winners(
                 scope,
                 entry,
                 attrs(year, [alice.id]),
                 Date.new!(year, 1, 1)
               )

      assert "can't be in the future" in errors_on(changeset).won_on

      assert {:error, changeset} =
               Schnipo.update_winners(scope, entry, attrs(year, [Ecto.UUID.generate()]))

      assert "contains unknown players" in errors_on(changeset).player_ids

      assert {:error, changeset} = Schnipo.update_winners(scope, entry, attrs(year, []))
      assert "needs at least one player" in errors_on(changeset).player_ids

      assert winner_ids(year) == [alice.id]
    end
  end

  describe "get_winners_for_edit/1" do
    test "finds an entry by integer or string year, nil otherwise", %{alice: alice} do
      year = unique_year()
      schnipo_fixture(year, [alice.id])

      assert %{year: ^year} = Schnipo.get_winners_for_edit(year)
      assert %{year: ^year} = Schnipo.get_winners_for_edit("#{year}")
      assert Schnipo.get_winners_for_edit("abc") == nil
      assert Schnipo.get_winners_for_edit(year + 5000) == nil
    end
  end

  describe "list_player_wins/1" do
    test "returns only the player's years, newest first", %{scope: scope, alice: alice, bob: bob} do
      year = unique_year()
      {:ok, _} = Schnipo.record_winners(scope, attrs(year, [alice.id]))
      {:ok, _} = Schnipo.record_winners(scope, attrs(year + 1, [alice.id, bob.id]))
      {:ok, _} = Schnipo.record_winners(scope, attrs(year + 2, [bob.id]))

      assert Schnipo.list_player_wins(alice.id) == [year + 1, year]
      assert Schnipo.list_player_wins(bob.id) == [year + 2, year + 1]
    end
  end
end
