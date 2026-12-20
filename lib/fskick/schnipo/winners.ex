defmodule Fskick.Schnipo.Winners do
  @moduledoc """
  Read-model schema for one year's Schnipo winners.

  Written by `Fskick.Schnipo.Projectors.Winners` in response to
  `Fskick.Schnipo.Events.WinnersRecorded`. The winning players are rows of
  `Fskick.Schnipo.WinnerPlayer`, reachable through the `:players`
  association. The association is Ecto metadata only: projected tables carry
  no database foreign keys, because projectors are independent subscriptions
  with no ordering guarantee between them.
  """

  use Ecto.Schema

  @primary_key {:year, :integer, autogenerate: false}
  schema "schnipo_winners" do
    field :won_on, :date
    field :created_at, :utc_datetime_usec

    many_to_many :players, Fskick.Players.Player,
      join_through: Fskick.Schnipo.WinnerPlayer,
      join_keys: [year: :year, player_id: :id]
  end
end
