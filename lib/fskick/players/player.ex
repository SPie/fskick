defmodule Fskick.Players.Player do
  @moduledoc """
  Read-model schema for players.

  Written by `Fskick.Players.Projectors.Player` in response to
  `Fskick.Players.Events.PlayerCreated`, `Fskick.Players.Events.PlayerRenamed`
  and `Fskick.Players.Events.PlayerChanged`. Used for queries and
  cross-aggregate uniqueness checks; not used for user input casting.

  A player has at most one user (`Fskick.Users.User` holds the foreign key).
  """

  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: false}
  schema "players" do
    field :name, :string
    field :created_at, :utc_datetime_usec
    has_one :user, Fskick.Users.User

    timestamps()
  end
end
