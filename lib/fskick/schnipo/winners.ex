defmodule Fskick.Schnipo.Winners do
  @moduledoc """
  Read-model schema for one year's Schnipo winners.

  Written by `Fskick.Schnipo.Projectors.Winners` in response to
  `Fskick.Schnipo.Events.WinnersRecorded`. The winners are stored as player
  ids (no foreign keys, as with every projected table) and resolved to
  players at read time; `players` is filled by `Fskick.Schnipo.list_winners/0`.
  """

  use Ecto.Schema

  @primary_key {:year, :integer, autogenerate: false}
  schema "schnipo_winners" do
    field :won_on, :date
    field :player_ids, {:array, :binary_id}, default: []
    field :created_at, :utc_datetime_usec
    field :players, {:array, :any}, virtual: true, default: []
  end
end
