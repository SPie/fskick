defmodule Fskick.Schnipo.WinnersForm do
  @moduledoc """
  Backs the Schnipo winners form: the date of the tournament and the
  winning players (a list of player ids).

  The form adds the rules that need lookups or the clock — no future date and
  every player must exist — and turns a valid submission into one
  `RecordWinners` command, whose own rules (at least one player, no
  duplicates, year not taken) stay on the command. Its errors are merged onto
  the form changeset.
  """

  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Fskick.Players.Player
  alias Fskick.Repo
  alias Fskick.Schnipo.Commands.RecordWinners

  @primary_key false
  embedded_schema do
    field :won_on, :date
    field :player_ids, {:array, :binary_id}, default: []
  end

  @doc "A changeset over the form without validation, for the initial render."
  def changeset(attrs \\ %{}), do: cast(%__MODULE__{}, attrs, [:won_on, :player_ids])

  @doc """
  The form changeset with the errors a submission would get, marked for
  display. Dispatches nothing. `today` is the latest allowed date.
  """
  def validate(attrs, today) do
    {changeset, _result} = build(attrs, nil, today)
    Map.put(changeset, :action, :validate)
  end

  @doc """
  The validated `RecordWinners` command for a submission, issued on behalf of
  the user `created_by`. Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def command(attrs, created_by, today) do
    case build(attrs, created_by, today) do
      {changeset, {:ok, command}} ->
        with {:ok, _form} <- apply_action(changeset, :insert), do: {:ok, command}

      {changeset, _invalid} ->
        apply_action(changeset, :insert)
    end
  end

  defp build(attrs, created_by, today) do
    changeset =
      attrs
      |> changeset()
      |> validate_required([:won_on])
      |> validate_not_in_future(today)
      |> validate_players_exist()

    if changeset.valid? do
      form = apply_changes(changeset)

      result =
        RecordWinners.new(%{
          won_on: form.won_on,
          player_ids: form.player_ids,
          created_by: created_by
        })

      {merge_errors(result, changeset), result}
    else
      {changeset, :invalid}
    end
  end

  defp validate_not_in_future(changeset, today) do
    validate_change(changeset, :won_on, fn :won_on, date ->
      if Date.after?(date, today), do: [won_on: "can't be in the future"], else: []
    end)
  end

  defp validate_players_exist(changeset) do
    validate_change(changeset, :player_ids, fn :player_ids, ids ->
      found = Repo.aggregate(from(p in Player, where: p.id in ^ids), :count)

      if found == length(Enum.uniq(ids)),
        do: [],
        else: [player_ids: "contains unknown players"]
    end)
  end

  defp merge_errors({:ok, _command}, changeset), do: changeset

  defp merge_errors({:error, %Ecto.Changeset{errors: errors}}, changeset) do
    Enum.reduce(errors, changeset, fn {field, {message, opts}}, acc ->
      add_error(acc, form_field(field), message, opts)
    end)
  end

  defp form_field(field) when field in [:won_on, :player_ids], do: field

  defp form_field(field),
    do: raise(ArgumentError, "unexpected error on non-form field #{inspect(field)}")
end
