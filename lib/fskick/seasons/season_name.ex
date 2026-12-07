defmodule Fskick.Seasons.SeasonName do
  @moduledoc """
  The rules for a season name, shared by every command that sets one
  (`CreateSeason`, `ChangeSeason`): trimmed, present and not used by another
  season.

  Availability is checked against the read model. The changeset's own
  `season_id`, when set, is excluded so a season keeps its current name
  valid during a change.
  """

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Fskick.Repo
  alias Fskick.Seasons.Season

  @doc """
  Trims and validates the `:name` field of `changeset`.
  """
  def validate(%Ecto.Changeset{} = changeset) do
    changeset
    |> update_change(:name, &trim/1)
    |> validate_required([:name])
    |> validate_available()
  end

  defp validate_available(%Ecto.Changeset{valid?: false} = changeset), do: changeset

  defp validate_available(changeset) do
    changeset
    |> get_field(:name)
    |> taken_query(get_field(changeset, :season_id))
    |> Repo.exists?()
    |> if do
      add_error(changeset, :name, "has already been taken")
    else
      changeset
    end
  end

  defp taken_query(name, nil), do: from(s in Season, where: s.name == ^name)

  defp taken_query(name, season_id),
    do: from(s in Season, where: s.name == ^name and s.id != ^season_id)

  defp trim(nil), do: nil
  defp trim(value) when is_binary(value), do: String.trim(value)
end
