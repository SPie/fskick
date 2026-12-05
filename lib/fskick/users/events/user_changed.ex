defmodule Fskick.Users.Events.UserChanged do
  @moduledoc """
  A user edited another user's data (today: the email) on the player edit page.

  Kept apart from `Fskick.Users.Events.UserEmailChanged` (self-service) for the
  audit trail: `changed_by` is the id of the user who made the change.

  `email` is PII and is crypto-shredded under the *changed* user's key;
  `changed_by` is a plain id and stays cleartext.
  """

  @derive Jason.Encoder
  defstruct [:user_id, :email, :changed_by]

  defimpl Fskick.PII do
    def spec(_event), do: %{key_field: :user_id, fields: [:email]}
  end
end
