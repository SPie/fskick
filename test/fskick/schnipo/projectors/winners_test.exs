defmodule Fskick.Schnipo.Projectors.WinnersTest do
  @moduledoc """
  The edit events must give the same rows in any order. They are applied
  through the projector's handler directly, on top of the rows of a recorded
  entry.
  """

  use Fskick.DataCase, async: false

  import Fskick.SchnipoFixtures

  alias Fskick.Players
  alias Fskick.Schnipo.Events.WinnerAdded
  alias Fskick.Schnipo.Events.WinnerRemoved
  alias Fskick.Schnipo.Events.WinnersRescheduled
  alias Fskick.Schnipo.WinnerPlayer
  alias Fskick.Schnipo.Winners

  defp player(name) do
    {:ok, player} = Players.create_player("#{name}-#{System.unique_integer([:positive])}")
    player
  end

  defp rows(year) do
    {Repo.get(Winners, year).won_on,
     WinnerPlayer
     |> Repo.all()
     |> Enum.filter(&(&1.year == year))
     |> Enum.map(& &1.player_id)
     |> Enum.sort()}
  end

  test "any order of the edit events gives the same rows" do
    [alice, bob, carol] = Enum.map(~w(Alice Bob Carol), &player/1)

    # Both entries first: projecting with a made-up event number moves the
    # projector's position past anything recorded afterwards.
    years =
      for _ <- 1..2 do
        year = unique_year()
        schnipo_fixture(year, [alice.id, bob.id])
        year
      end

    results =
      for {year, order} <- Enum.zip(years, [:forward, :reverse]) do
        events = [
          %WinnersRescheduled{year: year, won_on: Date.new!(year, 12, 1)},
          %WinnerRemoved{year: year, player_id: alice.id},
          %WinnerAdded{year: year, player_id: carol.id}
        ]

        events = if order == :reverse, do: Enum.reverse(events), else: events
        Enum.each(events, &project/1)
        {year, rows(year)}
      end

    [{year1, {date1, ids1}}, {year2, {date2, ids2}}] = results
    assert Date.new!(year1, 12, 1) == date1 and Date.new!(year2, 12, 1) == date2
    assert ids1 == ids2
    assert ids1 == Enum.sort([bob.id, carol.id])
  end

  test "adding a player twice keeps one row" do
    alice = player("Alice")
    year = unique_year()
    schnipo_fixture(year, [alice.id])

    event = %WinnerAdded{year: year, player_id: alice.id}
    project(event)
    project(event)

    assert {_date, [id]} = rows(year)
    assert id == alice.id
  end

  # Runs the projector's handler for `event` like Commanded would.
  defp project(event) do
    metadata = %{
      handler_name: "Fskick.Schnipo.Projectors.Winners.v1",
      event_number: System.unique_integer([:positive, :monotonic]) + 1_000_000,
      created_at: DateTime.utc_now()
    }

    :ok = Fskick.Schnipo.Projectors.Winners.handle(event, metadata)
  end
end
