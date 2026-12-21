defmodule Fskick.Schnipo.Aggregates.WinnersTest do
  use ExUnit.Case, async: true

  alias Fskick.Schnipo.Aggregates.Winners
  alias Fskick.Schnipo.Commands.ChangeSchnipoEntry
  alias Fskick.Schnipo.Commands.DeleteSchnipoEntry
  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Schnipo.Events.SchnipoEntryDeleted
  alias Fskick.Schnipo.Events.WinnerAdded
  alias Fskick.Schnipo.Events.WinnerRemoved
  alias Fskick.Schnipo.Events.WinnersRecorded
  alias Fskick.Schnipo.Events.WinnersRescheduled

  @command %RecordWinners{
    year: 2025,
    won_on: ~D[2025-12-25],
    player_ids: ["a", "b"],
    created_by: "u"
  }

  test "records the winners of a fresh year" do
    assert %WinnersRecorded{
             year: 2025,
             won_on: ~D[2025-12-25],
             player_ids: ["a", "b"],
             created_by: "u"
           } = Winners.execute(%Winners{}, @command)
  end

  test "rejects a second entry for the year" do
    state = Winners.apply(%Winners{}, Winners.execute(%Winners{}, @command))

    assert {:error, :already_created} = Winners.execute(state, @command)
  end

  describe "DeleteSchnipoEntry" do
    test "emits SchnipoEntryDeleted for an existing entry" do
      state = Winners.apply(%Winners{}, Winners.execute(%Winners{}, @command))

      assert %SchnipoEntryDeleted{year: 2025, deleted_by: "u"} =
               Winners.execute(state, %DeleteSchnipoEntry{year: 2025, deleted_by: "u"})
    end

    test "rejects a year without an entry" do
      assert {:error, :not_found} = Winners.execute(%Winners{}, %DeleteSchnipoEntry{year: 2025})
    end

    test "frees the year to be recorded again" do
      state = Winners.apply(%Winners{}, Winners.execute(%Winners{}, @command))
      deleted = Winners.apply(state, %SchnipoEntryDeleted{year: 2025})

      assert deleted == %Winners{}
      assert %WinnersRecorded{} = Winners.execute(deleted, @command)
    end
  end

  describe "ChangeSchnipoEntry" do
    defp recorded(), do: Winners.apply(%Winners{}, Winners.execute(%Winners{}, @command))

    defp change(attrs) do
      struct!(
        %ChangeSchnipoEntry{
          year: 2025,
          won_on: ~D[2025-12-25],
          player_ids: ["a", "b"],
          changed_by: "u"
        },
        attrs
      )
    end

    test "rejects an entry that was never recorded" do
      assert {:error, :not_found} = Winners.execute(%Winners{}, change(%{}))
    end

    test "emits nothing when nothing differs" do
      assert [] = Winners.execute(recorded(), change(%{}))
      assert [] = Winners.execute(recorded(), change(%{player_ids: ["b", "a"]}))
    end

    test "reschedules only the date" do
      assert [%WinnersRescheduled{year: 2025, won_on: ~D[2025-12-24], changed_by: "u"}] =
               Winners.execute(recorded(), change(%{won_on: ~D[2025-12-24]}))
    end

    test "adds and removes winners" do
      events = Winners.execute(recorded(), change(%{player_ids: ["b", "c", "d"]}))

      assert [
               %WinnerRemoved{year: 2025, player_id: "a", changed_by: "u"},
               %WinnerAdded{year: 2025, player_id: "c", changed_by: "u"},
               %WinnerAdded{year: 2025, player_id: "d", changed_by: "u"}
             ] = events
    end

    test "emits every kind of change in one go" do
      events =
        Winners.execute(recorded(), change(%{won_on: ~D[2025-12-01], player_ids: ["c"]}))

      assert [WinnersRescheduled, WinnerRemoved, WinnerRemoved, WinnerAdded] ==
               Enum.map(events, & &1.__struct__)
    end

    test "tracks the changes in its state" do
      state = recorded()
      events = Winners.execute(state, change(%{won_on: ~D[2025-12-01], player_ids: ["b", "c"]}))
      state = Enum.reduce(events, state, &Winners.apply(&2, &1))

      assert %Winners{won_on: ~D[2025-12-01], player_ids: ["b", "c"]} = state
    end

    test "compares the date of a state rebuilt from the store (ISO string)" do
      state = %Winners{year: 2025, won_on: "2025-12-25", player_ids: ["a", "b"]}

      assert [] = Winners.execute(state, change(%{}))
      assert [%WinnersRescheduled{}] = Winners.execute(state, change(%{won_on: ~D[2025-12-26]}))
    end
  end
end
