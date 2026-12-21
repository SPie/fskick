defmodule Fskick.Schnipo.WinnersForm do
  @moduledoc """
  Backs the Schnipo winners form: the date of the tournament and the
  winning players (a list of player ids).

  The form adds the rules that need lookups or the clock — no future date and
  every player must exist — and turns a valid submission into one
  `RecordWinners` command (or, when editing an entry, one `ChangeSchnipoEntry`
  command), whose own rules (at least one player, no
  duplicates, year not taken) stay on the command. Its errors are merged onto
  the form changeset.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Players.PlayersExist
  alias Fskick.Schnipo.Commands.ChangeSchnipoEntry
  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Schnipo.Winners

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
    {changeset, _result} = build(attrs, today, nil, &record_command(&1, nil))
    Map.put(changeset, :action, :validate)
  end

  @doc """
  Like `validate/2`, for editing `entry`: the date must also lie in the
  entry's year.
  """
  def validate_edit(%Winners{} = entry, attrs, today) do
    {changeset, _result} =
      build(attrs, today, entry.year, &ChangeSchnipoEntry.new(entry, form_attrs(&1)))

    Map.put(changeset, :action, :validate)
  end

  @doc """
  The validated `RecordWinners` command for a submission, issued on behalf of
  the user `created_by`. Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def command(attrs, created_by, today) do
    attrs
    |> build(today, nil, &record_command(&1, created_by))
    |> to_result()
  end

  @doc """
  The validated `ChangeSchnipoEntry` command for editing `entry` on behalf of
  the user `changed_by`. Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def change_command(%Winners{} = entry, attrs, changed_by, today) do
    attrs
    |> build(today, entry.year, &ChangeSchnipoEntry.new(entry, form_attrs(&1), changed_by))
    |> to_result()
  end

  defp to_result({changeset, {:ok, command}}) do
    with {:ok, _form} <- apply_action(changeset, :insert), do: {:ok, command}
  end

  defp to_result({changeset, _invalid}), do: apply_action(changeset, :insert)

  # `new_command` builds the command from the valid form. `year` limits the
  # date to that year when editing.
  defp build(attrs, today, year, new_command) do
    changeset =
      attrs
      |> changeset()
      |> validate_required([:won_on])
      |> validate_not_in_future(today)
      |> validate_in_year(year)
      |> PlayersExist.validate(:player_ids)

    if changeset.valid? do
      result = changeset |> apply_changes() |> new_command.()
      {merge_errors(result, changeset), result}
    else
      {changeset, :invalid}
    end
  end

  defp record_command(form, created_by),
    do: RecordWinners.new(Map.put(form_attrs(form), :created_by, created_by))

  defp form_attrs(form), do: %{won_on: form.won_on, player_ids: form.player_ids}

  defp validate_in_year(changeset, nil), do: changeset

  defp validate_in_year(changeset, year) do
    validate_change(changeset, :won_on, fn :won_on, date ->
      if date.year == year, do: [], else: [won_on: "must be in #{year}"]
    end)
  end

  defp validate_not_in_future(changeset, today) do
    validate_change(changeset, :won_on, fn :won_on, date ->
      if Date.after?(date, today), do: [won_on: "can't be in the future"], else: []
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
