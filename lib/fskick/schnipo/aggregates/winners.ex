defmodule Fskick.Schnipo.Aggregates.Winners do
  @moduledoc """
  One year's Schnipo tournament. The stream is `schnipo-<year>`, so a
  year can be recorded exactly once; structural validation lives on the
  commands.

  `ChangeSchnipoEntry` carries the complete target state; the aggregate emits
  only the events the difference calls for (`WinnersRescheduled`,
  `WinnerRemoved`, `WinnerAdded`). They are plain facts with no winners list
  or old values, and the projector gives the same rows whatever order they
  arrive in.

  `DeleteSchnipoEntry` emits `SchnipoEntryDeleted`, which resets the state to
  an empty `%Winners{}`: the year can be recorded again afterwards.
  """

  alias Fskick.Schnipo.Aggregates.Winners
  alias Fskick.Schnipo.Commands.ChangeSchnipoEntry
  alias Fskick.Schnipo.Commands.DeleteSchnipoEntry
  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Schnipo.Events.SchnipoEntryDeleted
  alias Fskick.Schnipo.Events.WinnerAdded
  alias Fskick.Schnipo.Events.WinnerRemoved
  alias Fskick.Schnipo.Events.WinnersRecorded
  alias Fskick.Schnipo.Events.WinnersRescheduled

  defstruct [:year, :won_on, player_ids: []]

  def execute(%Winners{year: nil}, %RecordWinners{} = command) do
    %WinnersRecorded{
      year: command.year,
      won_on: command.won_on,
      player_ids: command.player_ids,
      created_by: command.created_by
    }
  end

  def execute(%Winners{}, %RecordWinners{}), do: {:error, :already_created}

  def execute(%Winners{year: nil}, %ChangeSchnipoEntry{}), do: {:error, :not_found}

  def execute(%Winners{year: nil}, %DeleteSchnipoEntry{}), do: {:error, :not_found}

  def execute(%Winners{}, %DeleteSchnipoEntry{} = command) do
    %SchnipoEntryDeleted{year: command.year, deleted_by: command.deleted_by}
  end

  def execute(%Winners{} = state, %ChangeSchnipoEntry{} = command) do
    # The events are facts about the change and none depends on another:
    # the projector copes with any order, so this one is only a convention.
    List.flatten([
      reschedule_events(state, command),
      removal_events(state, command),
      addition_events(state, command)
    ])
  end

  defp reschedule_events(%Winners{won_on: won_on}, %ChangeSchnipoEntry{} = command) do
    if Date.compare(to_date(won_on), command.won_on) == :eq do
      []
    else
      [
        %WinnersRescheduled{
          year: command.year,
          won_on: command.won_on,
          changed_by: command.changed_by
        }
      ]
    end
  end

  defp removal_events(%Winners{player_ids: current}, command) do
    for player_id <- current -- command.player_ids do
      %WinnerRemoved{year: command.year, player_id: player_id, changed_by: command.changed_by}
    end
  end

  defp addition_events(%Winners{player_ids: current}, command) do
    for player_id <- command.player_ids -- current do
      %WinnerAdded{year: command.year, player_id: player_id, changed_by: command.changed_by}
    end
  end

  # After a rebuild from the event store the state holds the date as the ISO
  # string it was serialised to.
  defp to_date(%Date{} = date), do: date
  defp to_date(value) when is_binary(value), do: Date.from_iso8601!(value)

  def apply(%Winners{} = state, %WinnersRecorded{} = event) do
    %Winners{state | year: event.year, won_on: event.won_on, player_ids: event.player_ids}
  end

  def apply(%Winners{}, %SchnipoEntryDeleted{}), do: %Winners{}

  def apply(%Winners{} = state, %WinnersRescheduled{won_on: won_on}),
    do: %Winners{state | won_on: won_on}

  def apply(%Winners{} = state, %WinnerAdded{player_id: player_id}),
    do: %Winners{state | player_ids: state.player_ids ++ [player_id]}

  def apply(%Winners{} = state, %WinnerRemoved{player_id: player_id}),
    do: %Winners{state | player_ids: List.delete(state.player_ids, player_id)}
end
