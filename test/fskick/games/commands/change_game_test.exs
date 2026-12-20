defmodule Fskick.Games.Commands.ChangeGameTest do
  use ExUnit.Case, async: true

  alias Fskick.Games.Commands.ChangeGame
  alias Fskick.Games.Game

  @game %Game{id: "0e9f8d9e-3e0f-4b0e-8d5e-5b6b8d0a1111"}

  defp attrs(overrides \\ %{}) do
    Map.merge(
      %{
        played_at: ~U[2026-04-01 12:00:00.000000Z],
        team_a: [Ecto.UUID.generate()],
        team_b: [Ecto.UUID.generate()],
        outcome: :team_a_won
      },
      overrides
    )
  end

  test "builds the command for the game, recording who changed it" do
    changed_by = Ecto.UUID.generate()

    assert {:ok, %ChangeGame{} = command} = ChangeGame.new(@game, attrs(), changed_by)
    assert command.game_id == @game.id
    assert command.changed_by == changed_by
  end

  test "takes the game id from the game, never from the attrs" do
    assert {:ok, command} = ChangeGame.new(@game, attrs(%{game_id: Ecto.UUID.generate()}))
    assert command.game_id == @game.id
  end

  test "requires the date, both teams and the outcome" do
    assert {:error, changeset} = ChangeGame.new(@game, %{})
    assert %{played_at: _, team_a: _, team_b: _, outcome: _} = errors(changeset)
  end

  test "applies the roster rules" do
    id = Ecto.UUID.generate()

    assert {:error, changeset} = ChangeGame.new(@game, attrs(%{team_a: [id], team_b: [id]}))
    assert "shares players with team_a" in errors(changeset).team_b

    assert {:error, changeset} = ChangeGame.new(@game, attrs(%{team_a: [id, id]}))
    assert "contains duplicate players" in errors(changeset).team_a
  end

  defp errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, _opts} -> message end)
  end
end
