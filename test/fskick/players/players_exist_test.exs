defmodule Fskick.Players.PlayersExistTest do
  use Fskick.DataCase, async: true

  alias Fskick.Players.Player
  alias Fskick.Players.PlayersExist

  @types %{ids: {:array, :binary_id}}

  defp validate(ids) do
    {%{}, @types} |> cast(%{ids: ids}, [:ids]) |> PlayersExist.validate(:ids)
  end

  defp player!() do
    Repo.insert!(%Player{
      id: Ecto.UUID.generate(),
      name: "Player #{System.unique_integer([:positive])}",
      created_at: DateTime.utc_now()
    })
  end

  test "accepts existing players, with duplicates" do
    player = player!()

    assert validate([player.id, player.id]).valid?
  end

  test "accepts an empty list" do
    assert validate([]).valid?
  end

  test "rejects a list with an unknown player" do
    player = player!()

    assert "contains unknown players" in errors_on(validate([player.id, Ecto.UUID.generate()])).ids
  end
end
