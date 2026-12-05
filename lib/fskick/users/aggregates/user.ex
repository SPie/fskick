defmodule Fskick.Users.Aggregates.User do
  @moduledoc """
  User aggregate root. Enforces state-dependent invariants only —
  structural validation lives on the command.

  The aggregate deliberately holds **no PII** (no email) so that Commanded
  snapshots of its state never carry personal data.
  """

  alias Fskick.Users.Aggregates.User
  alias Fskick.Users.Commands.ChangeUser
  alias Fskick.Users.Commands.ChangeUserEmail
  alias Fskick.Users.Commands.ChangeUserPassword
  alias Fskick.Users.Commands.DeleteUserData
  alias Fskick.Users.Commands.LogInUser
  alias Fskick.Users.Commands.LogOutUser
  alias Fskick.Users.Commands.RegisterUser
  alias Fskick.Users.Commands.ResetUserPassword
  alias Fskick.Users.Events.UserChanged
  alias Fskick.Users.Events.UserDataDeleted
  alias Fskick.Users.Events.UserEmailChanged
  alias Fskick.Users.Events.UserLoggedIn
  alias Fskick.Users.Events.UserLoggedOut
  alias Fskick.Users.Events.UserPasswordChanged
  alias Fskick.Users.Events.UserPasswordReset
  alias Fskick.Users.Events.UserRegistered

  # `erased` is set by `UserDataDeleted`: the user's crypto key is gone, so an
  # event carrying their PII can no longer be appended (the serializer raises).
  defstruct [:user_id, :player_id, erased: false]

  def execute(%User{user_id: nil}, %RegisterUser{} = command) do
    %UserRegistered{
      user_id: command.user_id,
      player_id: command.player_id,
      email: command.email,
      hashed_password: command.hashed_password
    }
  end

  def execute(%User{}, %RegisterUser{}) do
    {:error, :already_created}
  end

  def execute(%User{user_id: nil}, %DeleteUserData{}) do
    {:error, :not_found}
  end

  def execute(%User{user_id: id}, %DeleteUserData{}) do
    %UserDataDeleted{user_id: id}
  end

  def execute(%User{user_id: nil}, %LogInUser{}) do
    {:error, :not_found}
  end

  def execute(%User{}, %LogInUser{} = command) do
    %UserLoggedIn{
      user_id: command.user_id,
      session_id: command.session_id,
      expires_at: command.expires_at
    }
  end

  def execute(%User{user_id: nil}, %LogOutUser{}) do
    {:error, :not_found}
  end

  def execute(%User{}, %LogOutUser{} = command) do
    %UserLoggedOut{user_id: command.user_id, session_id: command.session_id}
  end

  def execute(%User{user_id: nil}, %ChangeUserEmail{}) do
    {:error, :not_found}
  end

  def execute(%User{}, %ChangeUserEmail{} = command) do
    %UserEmailChanged{user_id: command.user_id, email: command.email}
  end

  def execute(%User{user_id: nil}, %ChangeUser{}) do
    {:error, :not_found}
  end

  # Another user's edit can race an erasure, so it is rejected here.
  def execute(%User{erased: true}, %ChangeUser{}) do
    {:error, :not_found}
  end

  def execute(%User{}, %ChangeUser{} = command) do
    %UserChanged{
      user_id: command.user_id,
      email: command.email,
      changed_by: command.changed_by
    }
  end

  def execute(%User{user_id: nil}, %ChangeUserPassword{}) do
    {:error, :not_found}
  end

  def execute(%User{}, %ChangeUserPassword{} = command) do
    %UserPasswordChanged{user_id: command.user_id, hashed_password: command.hashed_password}
  end

  def execute(%User{user_id: nil}, %ResetUserPassword{}) do
    {:error, :not_found}
  end

  def execute(%User{}, %ResetUserPassword{} = command) do
    %UserPasswordReset{user_id: command.user_id, hashed_password: command.hashed_password}
  end

  def apply(%User{} = state, %UserRegistered{user_id: id, player_id: player_id}) do
    %User{state | user_id: id, player_id: player_id}
  end

  def apply(%User{} = state, %UserDataDeleted{}) do
    %User{state | erased: true}
  end

  # Login and logout are audit history: they append to the user stream but leave
  # the aggregate state untouched, so state does not grow with every session.
  # (The stream does grow, which lengthens aggregate rebuilds; if that ever
  # matters, Commanded snapshotting is the lever.)
  def apply(%User{} = state, %UserLoggedIn{}), do: state

  def apply(%User{} = state, %UserLoggedOut{}), do: state

  # The aggregate holds neither the email nor the password hash, so these only
  # append to the stream.
  def apply(%User{} = state, %UserEmailChanged{}), do: state

  def apply(%User{} = state, %UserChanged{}), do: state

  def apply(%User{} = state, %UserPasswordChanged{}), do: state

  def apply(%User{} = state, %UserPasswordReset{}), do: state
end
