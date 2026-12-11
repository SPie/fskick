defmodule Fskick.EventStore.JsonSerializerTest do
  use Fskick.DataCase

  alias Fskick.EventStore.JsonSerializer
  alias Fskick.Users.Crypto
  alias Fskick.Users.Events.UserChanged
  alias Fskick.Users.Events.UserEmailChanged
  alias Fskick.Users.Events.UserRegistered

  @type_config [type: "Elixir.Fskick.Users.Events.UserRegistered"]

  setup do
    user_id = Ecto.UUID.generate()
    :ok = Crypto.generate_key(user_id)
    %{user_id: user_id}
  end

  test "encrypts PII on serialize and decrypts on deserialize", %{user_id: user_id} do
    event = %UserRegistered{
      user_id: user_id,
      player_id: Ecto.UUID.generate(),
      email: "alice@example.com",
      hashed_password: "$argon2id$hash"
    }

    json = JsonSerializer.serialize(event)

    # Email is ciphertext at rest; hashed_password stays cleartext.
    decoded = Jason.decode!(json)
    refute decoded["email"] == "alice@example.com"
    assert decoded["hashed_password"] == "$argon2id$hash"
    assert decoded["user_id"] == user_id

    # Round-trips back to cleartext.
    assert %UserRegistered{email: "alice@example.com", hashed_password: "$argon2id$hash"} =
             JsonSerializer.deserialize(json, @type_config)
  end

  test "tombstones the PII field when the key is gone (forgotten user)", %{user_id: user_id} do
    event = %UserRegistered{
      user_id: user_id,
      player_id: Ecto.UUID.generate(),
      email: "alice@example.com",
      hashed_password: "$argon2id$hash"
    }

    json = JsonSerializer.serialize(event)
    {:ok, _} = Crypto.delete_key(user_id)

    assert %UserRegistered{email: "[redacted]", hashed_password: "$argon2id$hash"} =
             JsonSerializer.deserialize(json, @type_config)
  end

  test "crypto-shreds the email of UserEmailChanged", %{user_id: user_id} do
    type_config = [type: "Elixir.Fskick.Users.Events.UserEmailChanged"]
    json = JsonSerializer.serialize(%UserEmailChanged{user_id: user_id, email: "new@example.com"})

    refute Jason.decode!(json)["email"] == "new@example.com"

    assert %UserEmailChanged{email: "new@example.com"} =
             JsonSerializer.deserialize(json, type_config)

    {:ok, _} = Crypto.delete_key(user_id)

    assert %UserEmailChanged{email: "[redacted]"} = JsonSerializer.deserialize(json, type_config)
  end

  test "crypto-shreds the email of UserChanged but not who changed it", %{user_id: user_id} do
    type_config = [type: "Elixir.Fskick.Users.Events.UserChanged"]
    actor = Ecto.UUID.generate()

    json =
      JsonSerializer.serialize(%UserChanged{
        user_id: user_id,
        email: "new@example.com",
        changed_by: actor
      })

    decoded = Jason.decode!(json)
    refute decoded["email"] == "new@example.com"
    assert decoded["changed_by"] == actor

    assert %UserChanged{email: "new@example.com", changed_by: ^actor} =
             JsonSerializer.deserialize(json, type_config)

    {:ok, _} = Crypto.delete_key(user_id)

    assert %UserChanged{email: "[redacted]", changed_by: ^actor} =
             JsonSerializer.deserialize(json, type_config)
  end

  test "leaves non-PII events untouched" do
    event = %Fskick.Players.Events.PlayerCreated{player_id: Ecto.UUID.generate(), name: "Bob"}
    json = JsonSerializer.serialize(event)

    assert Jason.decode!(json)["name"] == "Bob"

    assert %Fskick.Players.Events.PlayerCreated{name: "Bob"} =
             JsonSerializer.deserialize(json, type: "Elixir.Fskick.Players.Events.PlayerCreated")
  end

  test "decodes a GameCreated stored before created_by existed with a nil created_by" do
    game_id = Ecto.UUID.generate()

    json =
      Jason.encode!(%{
        game_id: game_id,
        season_id: Ecto.UUID.generate(),
        played_at: "2025-03-01T19:00:00.000000Z",
        team_a: [Ecto.UUID.generate()],
        team_b: [],
        outcome: "draw"
      })

    assert %Fskick.Games.Events.GameCreated{game_id: ^game_id, created_by: nil} =
             JsonSerializer.deserialize(json, type: "Elixir.Fskick.Games.Events.GameCreated")
  end
end
