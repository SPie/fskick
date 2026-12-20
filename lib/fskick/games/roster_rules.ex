defmodule Fskick.Games.RosterRules do
  @moduledoc """
  The structural rules on a game's two teams and its outcome, shared by
  `Fskick.Games.Commands.CreateGame` and `Fskick.Games.Commands.ChangeGame`:
  at least one player in total, no duplicate players within or across teams,
  and — when one team is empty — that the populated team cannot be the
  winner (only the outcomes the empty team "wins", or `:draw`, are valid).

  Expects a changeset with `team_a`, `team_b` and `outcome` fields.
  """

  import Ecto.Changeset

  @doc "Applies every roster rule to `changeset`."
  def validate(%Ecto.Changeset{} = changeset) do
    changeset
    |> validate_at_least_one_player()
    |> validate_outcome_when_team_empty()
    |> validate_no_duplicate_players(:team_a)
    |> validate_no_duplicate_players(:team_b)
    |> validate_no_overlap()
  end

  defp validate_at_least_one_player(changeset) do
    team_a = get_field(changeset, :team_a) || []
    team_b = get_field(changeset, :team_b) || []

    if team_a == [] and team_b == [] do
      add_error(changeset, :team_a, "at least one team must contain a player")
    else
      changeset
    end
  end

  defp validate_outcome_when_team_empty(changeset) do
    team_a = get_field(changeset, :team_a) || []
    team_b = get_field(changeset, :team_b) || []
    outcome = get_field(changeset, :outcome)

    cond do
      team_a != [] and team_b != [] -> changeset
      team_a == [] and team_b == [] -> changeset
      team_b == [] and outcome == :team_a_won -> empty_team_win_error(changeset)
      team_a == [] and outcome == :team_b_won -> empty_team_win_error(changeset)
      true -> changeset
    end
  end

  defp empty_team_win_error(changeset) do
    add_error(changeset, :outcome, "populated team cannot win without an opponent")
  end

  defp validate_no_duplicate_players(changeset, field) do
    case get_field(changeset, field) do
      list when is_list(list) ->
        if length(Enum.uniq(list)) == length(list) do
          changeset
        else
          add_error(changeset, field, "contains duplicate players")
        end

      _ ->
        changeset
    end
  end

  defp validate_no_overlap(changeset) do
    team_a = get_field(changeset, :team_a) || []
    team_b = get_field(changeset, :team_b) || []

    case MapSet.intersection(MapSet.new(team_a), MapSet.new(team_b)) |> MapSet.to_list() do
      [] ->
        changeset

      _overlap ->
        add_error(changeset, :team_b, "shares players with team_a")
    end
  end
end
