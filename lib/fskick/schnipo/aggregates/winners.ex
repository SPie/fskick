defmodule Fskick.Schnipo.Aggregates.Winners do
  @moduledoc """
  One year's Schnipo tournament. The stream is `schnipo-<year>`, so a
  year can be recorded exactly once; structural validation lives on the
  command.
  """

  alias Fskick.Schnipo.Aggregates.Winners
  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Schnipo.Events.WinnersRecorded

  defstruct [:year]

  def execute(%Winners{year: nil}, %RecordWinners{} = command) do
    %WinnersRecorded{
      year: command.year,
      won_on: command.won_on,
      player_ids: command.player_ids,
      created_by: command.created_by
    }
  end

  def execute(%Winners{}, %RecordWinners{}), do: {:error, :already_created}

  def apply(%Winners{} = state, %WinnersRecorded{year: year}), do: %Winners{state | year: year}
end
