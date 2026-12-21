defmodule Fskick.Schnipo.WinnerRules do
  @moduledoc """
  The structural rules on a Schnipo entry's winners, shared by
  `Fskick.Schnipo.Commands.RecordWinners` and
  `Fskick.Schnipo.Commands.ChangeSchnipoEntry`: at least one player and no
  player twice.

  Expects a changeset with a `player_ids` field.
  """

  import Ecto.Changeset

  @doc "Applies every winner rule to `changeset`."
  def validate(%Ecto.Changeset{} = changeset) do
    case get_field(changeset, :player_ids) do
      ids when ids in [nil, []] ->
        add_error(changeset, :player_ids, "needs at least one player")

      ids ->
        if length(Enum.uniq(ids)) == length(ids),
          do: changeset,
          else: add_error(changeset, :player_ids, "contains duplicate players")
    end
  end
end
