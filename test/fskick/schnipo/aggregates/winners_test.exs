defmodule Fskick.Schnipo.Aggregates.WinnersTest do
  use ExUnit.Case, async: true

  alias Fskick.Schnipo.Aggregates.Winners
  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Schnipo.Events.WinnersRecorded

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
end
