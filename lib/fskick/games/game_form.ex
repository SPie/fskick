defmodule Fskick.Games.GameForm do
  @moduledoc """
  Backs the game creation form: season, date, the two teams (lists of
  player ids) and the outcome.

  The form adds the rules that only apply to games entered in the web
  interface — both teams need a player, the date cannot lie in the future,
  and the season and players must exist — and turns a valid submission into
  one `CreateGame` command, whose own rules (duplicates, overlap, outcome)
  stay on the command. Its errors are merged onto the form changeset.

  The form picks a date, not a time: a game played today is stored with the
  current time, a game on an earlier date at 12:00 UTC of that day. Times
  are UTC throughout, matching the dates the games overview shows.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Players.Player
  alias Fskick.Repo
  alias Fskick.Seasons.Season

  @primary_key false
  embedded_schema do
    field :season_id, :binary_id
    field :played_at, :date
    field :team_a, {:array, :binary_id}, default: []
    field :team_b, {:array, :binary_id}, default: []
    # The command is the single source of the possible outcomes.
    field :outcome, Ecto.Enum, values: Ecto.Enum.values(CreateGame, :outcome)
  end

  @doc """
  A changeset over the form without validation, for the initial render.
  """
  def changeset(attrs \\ %{}) do
    cast(%__MODULE__{}, attrs, [:season_id, :played_at, :team_a, :team_b, :outcome])
  end

  @doc """
  The form changeset with the errors a submission would get, marked for
  display. Dispatches nothing. `now` decides what "today" is.
  """
  def validate(attrs, now) do
    {changeset, _command} = build(attrs, nil, now)
    Map.put(changeset, :action, :validate)
  end

  @doc """
  The validated `CreateGame` command for a submission, issued on behalf of
  the user `created_by`, with a freshly generated game id.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def command(attrs, created_by, now) do
    case build(attrs, created_by, now) do
      {changeset, {:ok, command}} ->
        with {:ok, _form} <- apply_action(changeset, :insert), do: {:ok, command}

      {changeset, _invalid} ->
        apply_action(changeset, :insert)
    end
  end

  defp build(attrs, created_by, now) do
    today = DateTime.to_date(now)

    changeset =
      attrs
      |> changeset()
      |> validate_required([:season_id, :played_at, :outcome])
      |> validate_team(:team_a)
      |> validate_team(:team_b)
      |> validate_not_in_future(today)
      |> validate_season_exists()
      |> validate_players_exist(:team_a)
      |> validate_players_exist(:team_b)

    # The command's own rules only run on an otherwise valid form, so a
    # submission never shows the same problem twice.
    if changeset.valid? do
      result = changeset |> apply_changes() |> new_command(created_by, now, today)
      {merge_errors(result, changeset), result}
    else
      {changeset, :invalid}
    end
  end

  defp validate_team(changeset, field) do
    case get_field(changeset, field) do
      [] -> add_error(changeset, field, "needs at least one player")
      _players -> changeset
    end
  end

  defp validate_not_in_future(changeset, today) do
    validate_change(changeset, :played_at, fn :played_at, date ->
      if Date.after?(date, today), do: [played_at: "can't be in the future"], else: []
    end)
  end

  defp validate_season_exists(changeset) do
    validate_change(changeset, :season_id, fn :season_id, id ->
      if Repo.exists?(from s in Season, where: s.id == ^id),
        do: [],
        else: [season_id: "does not exist"]
    end)
  end

  defp validate_players_exist(changeset, field) do
    validate_change(changeset, field, fn ^field, ids ->
      found = Repo.aggregate(from(p in Player, where: p.id in ^ids), :count)

      if found == length(Enum.uniq(ids)), do: [], else: [{field, "contains unknown players"}]
    end)
  end

  defp new_command(%__MODULE__{} = form, created_by, now, today) do
    CreateGame.new(%{
      game_id: Ecto.UUID.generate(),
      season_id: form.season_id,
      played_at: to_datetime(form.played_at, now, today),
      team_a: form.team_a,
      team_b: form.team_b,
      outcome: form.outcome,
      created_by: created_by
    })
  end

  defp to_datetime(today, now, today), do: now
  defp to_datetime(date, _now, _today), do: DateTime.new!(date, ~T[12:00:00.000000], "Etc/UTC")

  defp merge_errors({:ok, _command}, changeset), do: changeset

  defp merge_errors({:error, %Ecto.Changeset{errors: errors}}, changeset) do
    Enum.reduce(errors, changeset, fn {field, {message, opts}}, acc ->
      add_error(acc, form_field(field), message, opts)
    end)
  end

  defp form_field(field) when field in [:season_id, :team_a, :team_b, :outcome], do: field

  defp form_field(field),
    do: raise(ArgumentError, "unexpected error on non-form field #{inspect(field)}")
end
