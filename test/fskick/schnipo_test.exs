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
end
