defmodule Fskick.Players.PlayersExist do
  @moduledoc """
  The rule that every player id in a list field belongs to a player in the
  read model, shared by the forms that choose players
  (`Fskick.Games.GameForm`, `Fskick.Schnipo.WinnersForm`). Duplicates are
  not this rule's concern; the commands reject them.
  """

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Fskick.Players.Player
  alias Fskick.Repo

  @doc """
  Adds "contains unknown players" to `field` of `changeset` when its list of
  player ids names a player that does not exist. Does nothing while the
  field is unchanged or empty.
  """
  def validate(%Ecto.Changeset{} = changeset, field) when is_atom(field) do
    validate_change(changeset, field, fn ^field, ids ->
      found = Repo.aggregate(from(p in Player, where: p.id in ^ids), :count)

      if found == length(Enum.uniq(ids)), do: [], else: [{field, "contains unknown players"}]
    end)
  end
end
