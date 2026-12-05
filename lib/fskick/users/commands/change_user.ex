defmodule Fskick.Users.Commands.ChangeUser do
  @moduledoc """
  Command to change a user's data (today: the email) from the player edit page,
  on behalf of the user in `changed_by`.

  Structural validation lives here: presence, email format/normalisation and
  availability (against the read model, ignoring the user's own row). The
  state-dependent invariants (the user must exist and not be erased) live in
  the aggregate.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Users.Email

  @primary_key false
  embedded_schema do
    field :user_id, :binary_id
    field :email, :string
    field :changed_by, :binary_id
  end

  @doc """
  Build a validated `%ChangeUser{}` from raw attrs.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:user_id, :email, :changed_by])
    |> update_change(:email, &Email.normalize/1)
    |> validate_required([:user_id, :email, :changed_by])
    |> Email.validate()
    |> Email.validate_available()
    |> apply_action(:insert)
  end
end
