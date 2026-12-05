defmodule Fskick.Players.PlayerForm do
  @moduledoc """
  Backs the player edit form: the player's name and, when the player has a
  user, that user's email. The player must come with `:user` preloaded.

  The form spans two aggregates, like `Fskick.Users.ProfileForm` (in the other
  direction: this module makes `Players` reach into `Users`). It decides which
  commands a submission calls for and collects their errors onto one
  changeset; the validation rules themselves stay on the commands.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Players.Commands.ChangePlayer
  alias Fskick.Players.Player
  alias Fskick.Users.Commands.ChangeUser
  alias Fskick.Users.Email
  alias Fskick.Users.User

  @primary_key false
  embedded_schema do
    field :name, :string
    field :email, :string
  end

  @doc """
  A changeset over the form, with name and email defaulting to the current
  values. Without a user, the email is not cast at all.
  """
  def changeset(%Player{} = player, attrs \\ %{}) do
    cast(%__MODULE__{name: player.name, email: user_email(player)}, attrs, fields(player))
  end

  @doc """
  The form changeset with the errors of every command the submission calls
  for, marked for display. Dispatches nothing.
  """
  def validate(%Player{} = player, attrs, changed_by) do
    {changeset, _results} = build(player, attrs, changed_by)
    Map.put(changeset, :action, :validate)
  end

  @doc """
  The validated commands for a submission, issued on behalf of the user
  `changed_by`.

  A command is only built for what actually changed, compared with the current
  values after normalisation. The email is only considered when the player
  has a user.

  Returns `{:ok, commands}` or `{:error, changeset}` with the errors of every
  invalid command.
  """
  def commands(%Player{} = player, attrs, changed_by) do
    {changeset, results} = build(player, attrs, changed_by)

    with {:ok, _form} <- apply_action(changeset, :update) do
      {:ok, Enum.map(results, fn {:ok, command} -> command end)}
    end
  end

  defp build(player, attrs, changed_by) do
    changeset = changeset(player, attrs)

    results =
      Enum.reject(
        [
          change_player(changeset, player, changed_by),
          change_user(changeset, player, changed_by)
        ],
        &(&1 == :unchanged)
      )

    {Enum.reduce(results, changeset, &merge_errors/2), results}
  end

  defp fields(%Player{user: %User{}}), do: [:name, :email]
  defp fields(%Player{user: nil}), do: [:name]

  defp user_email(%Player{user: %User{email: email}}), do: email
  defp user_email(%Player{user: nil}), do: nil

  defp change_player(changeset, %Player{id: id, name: current_name}, changed_by) do
    case get_field(changeset, :name) do
      nil -> ChangePlayer.new(%{player_id: id, name: nil, changed_by: changed_by})
      name -> change_player(id, String.trim(name), current_name, changed_by)
    end
  end

  defp change_player(_id, name, name, _changed_by), do: :unchanged

  defp change_player(id, name, _current_name, changed_by),
    do: ChangePlayer.new(%{player_id: id, name: name, changed_by: changed_by})

  defp change_user(_changeset, %Player{user: nil}, _changed_by), do: :unchanged

  defp change_user(changeset, %Player{user: %User{id: id, email: current_email}}, changed_by) do
    case changeset |> get_field(:email) |> Email.normalize() do
      ^current_email -> :unchanged
      email -> ChangeUser.new(%{user_id: id, email: email, changed_by: changed_by})
    end
  end

  defp merge_errors({:ok, _command}, changeset), do: changeset

  defp merge_errors({:error, %Ecto.Changeset{errors: errors}}, changeset) do
    Enum.reduce(errors, changeset, fn {field, {message, opts}}, acc ->
      add_error(acc, form_field(field), message, opts)
    end)
  end

  defp form_field(field) when field in [:name, :email], do: field

  defp form_field(field),
    do: raise(ArgumentError, "unexpected error on non-form field #{inspect(field)}")
end
