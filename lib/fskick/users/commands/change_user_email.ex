defmodule Fskick.Users.Commands.ChangeUserEmail do
  @moduledoc """
  Command to change a user's email.

  Structural validation lives here: presence, email format/normalisation and
  availability (against the read model, ignoring the user's own row). The
  state-dependent invariant (the user must exist) lives in the aggregate.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Users.Email

  @primary_key false
  embedded_schema do
    field :user_id, :binary_id
    field :email, :string
  end

  @doc """
  Build a validated `%ChangeUserEmail{}` from raw attrs.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:user_id, :email])
    |> update_change(:email, &Email.normalize/1)
    |> validate_required([:user_id, :email])
    |> Email.validate()
    |> Email.validate_available()
    |> apply_action(:insert)
  end
end
