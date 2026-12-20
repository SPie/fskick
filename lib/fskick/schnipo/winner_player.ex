defmodule Fskick.Schnipo.WinnerPlayer do
  @moduledoc """
  Read-model row for one winning player of one year's Schnipo tournament.
  Written only by `Fskick.Schnipo.Projectors.Winners`, in the same
  transaction as the year's `Fskick.Schnipo.Winners` row.
  """

  use Ecto.Schema

  @primary_key false
  schema "schnipo_winner_players" do
    field :year, :integer, primary_key: true
    field :player_id, :binary_id, primary_key: true
  end
end
