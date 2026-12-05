defmodule Fskick.Users.Email do
  @moduledoc """
  The rules for a user's email address, shared by every command that accepts
  one and by login lookups.
  """

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias Fskick.Repo
  alias Fskick.Users.User

  @email_regex ~r/^[^\s]+@[^\s]+\.[^\s]+$/

  @doc "Trim and downcase an email; `nil` passes through."
  def normalize(nil), do: nil

  def normalize(value) when is_binary(value),
    do: value |> String.trim() |> String.downcase()

  @doc "Validate the format and length of the changeset's `:email`."
  def validate(changeset) do
    changeset
    |> validate_format(:email, @email_regex, message: "must be a valid email")
    |> validate_length(:email, max: 160)
  end

  @doc """
  Check that the changeset's `:email` is not used by another user, against
  the read model.

  The changeset's own `:user_id` is excluded, so a user keeps their current
  email valid; for a registration the fresh id matches no row. Skipped when
  the changeset is already invalid, so it never queries with a missing value.
  """
  def validate_available(%Ecto.Changeset{valid?: false} = changeset), do: changeset

  def validate_available(changeset) do
    email = get_field(changeset, :email)
    user_id = get_field(changeset, :user_id)

    if Repo.exists?(from u in User, where: u.email == ^email and u.id != ^user_id) do
      add_error(changeset, :email, "has already been taken")
    else
      changeset
    end
  end
end
