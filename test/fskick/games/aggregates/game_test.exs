defmodule Fskick.Games.Aggregates.GameTest do
  use ExUnit.Case, async: true

  alias Fskick.Games.Aggregates.Game
  alias Fskick.Games.Commands.AddPlayerToGame
  alias Fskick.Games.Commands.ChangeGame
  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Games.Commands.DeleteGame
  alias Fskick.Games.Events.GameCreated
  alias Fskick.Games.Events.GameDeleted
  alias Fskick.Games.Events.GameOutcomeChanged
  alias Fskick.Games.Events.GameRescheduled
  alias Fskick.Games.Events.PlayerAddedToGame
  alias Fskick.Games.Events.PlayerRemovedFromGame

  describe "execute/2 with DeleteGame" do
    setup do
      created = %GameCreated{
        game_id: "g",
        season_id: "s",
        played_at: ~U[2026-03-01 12:00:00Z],
        team_a: ["a"],
        team_b: ["b"],
        outcome: "team_a_won"
      }

      %{state: Game.apply(%Game{}, created)}
    end

    test "emits GameDeleted for an existing game", %{state: state} do
      assert %GameDeleted{game_id: "g", deleted_by: "u"} =
               Game.execute(state, %DeleteGame{game_id: "g", deleted_by: "u"})
    end

    test "rejects a game that never existed" do
      assert {:error, :not_found} = Game.execute(%Game{}, %DeleteGame{game_id: "g"})
    end

    test "treats a deleted game like one that never existed", %{state: state} do
      deleted = Game.apply(state, %GameDeleted{game_id: "g"})

      assert deleted == %Game{}
      assert {:error, :not_found} = Game.execute(deleted, %DeleteGame{game_id: "g"})

      assert {:error, :not_found} =
               Game.execute(deleted, %AddPlayerToGame{game_id: "g", player_id: "c", team: :team_a})
    end
  end

  describe "execute/2 with CreateGame" do
    test "emits GameCreated when aggregate is uninitialised" do
      cmd = %CreateGame{
        game_id: Ecto.UUID.generate(),
        season_id: Ecto.UUID.generate(),
        played_at: DateTime.utc_now(),
        team_a: [Ecto.UUID.generate(), Ecto.UUID.generate()],
        team_b: [Ecto.UUID.generate()],
        outcome: :team_a_won,
        created_by: Ecto.UUID.generate()
      }

      assert %GameCreated{
               game_id: game_id,
               season_id: season_id,
               played_at: played_at,
               team_a: team_a,
               team_b: team_b,
               outcome: "team_a_won",
               created_by: created_by
             } = Game.execute(%Game{}, cmd)

      assert created_by == cmd.created_by

      assert game_id == cmd.game_id
      assert season_id == cmd.season_id
      assert played_at == cmd.played_at
      assert team_a == cmd.team_a
      assert team_b == cmd.team_b
    end

    test "rejects when the game has already been created" do
      state = %Game{game_id: Ecto.UUID.generate()}
      cmd = %CreateGame{game_id: Ecto.UUID.generate()}

      assert {:error, :already_created} = Game.execute(state, cmd)
    end
  end

  describe "execute/2 with AddPlayerToGame" do
    setup do
      alice = Ecto.UUID.generate()
      bob = Ecto.UUID.generate()

      # Build the state the way Commanded does — by replaying the event.
      state =
        Game.apply(%Game{}, %GameCreated{
          game_id: Ecto.UUID.generate(),
          season_id: Ecto.UUID.generate(),
          played_at: ~U[2026-04-01 00:00:00.000000Z],
          team_a: [alice],
          team_b: [bob],
          outcome: "team_a_won"
        })

      %{state: state, alice: alice, bob: bob}
    end

    test "rejects when the game has never been created" do
      cmd = %AddPlayerToGame{
        game_id: Ecto.UUID.generate(),
        player_id: Ecto.UUID.generate(),
        team: :team_a
      }

      assert {:error, :not_found} = Game.execute(%Game{}, cmd)
    end

    test "emits PlayerAddedToGame enriched from aggregate state", %{state: state} do
      player_id = Ecto.UUID.generate()

      cmd = %AddPlayerToGame{game_id: state.game_id, player_id: player_id, team: :team_b}

      assert %PlayerAddedToGame{
               game_id: game_id,
               player_id: ^player_id,
               team: "team_b",
               season_id: season_id,
               played_at: played_at,
               outcome: "team_a_won"
             } = Game.execute(state, cmd)

      assert game_id == state.game_id
      assert season_id == state.season_id
      assert played_at == state.played_at
    end

    test "rejects a player already on team A", %{state: state, alice: alice} do
      cmd = %AddPlayerToGame{game_id: state.game_id, player_id: alice, team: :team_b}

      assert {:error, :already_in_game} = Game.execute(state, cmd)
    end

    test "rejects a player already on team B", %{state: state, bob: bob} do
      cmd = %AddPlayerToGame{game_id: state.game_id, player_id: bob, team: :team_b}

      assert {:error, :already_in_game} = Game.execute(state, cmd)
    end
  end

  describe "apply/2" do
    test "GameCreated sets all fields and indexes both teams into the roster" do
      alice = Ecto.UUID.generate()
      bob = Ecto.UUID.generate()

      event = %GameCreated{
        game_id: Ecto.UUID.generate(),
        season_id: Ecto.UUID.generate(),
        played_at: DateTime.utc_now(),
        team_a: [alice],
        team_b: [bob],
        outcome: "draw"
      }

      assert %Game{
               game_id: game_id,
               season_id: season_id,
               played_at: played_at,
               outcome: "draw",
               roster: roster
             } = Game.apply(%Game{}, event)

      assert game_id == event.game_id
      assert season_id == event.season_id
      assert played_at == event.played_at
      assert roster == %{alice => :team_a, bob => :team_b}
    end

    test "PlayerAddedToGame records the player under the named team" do
      alice = Ecto.UUID.generate()
      added = Ecto.UUID.generate()

      state = %Game{game_id: Ecto.UUID.generate(), outcome: "draw", roster: %{alice => :team_a}}

      # The event's team is a string — its JSON wire format — and is
      # converted back to an atom on the way into the roster.
      assert %Game{roster: %{^alice => :team_a, ^added => :team_b}} =
               Game.apply(state, %PlayerAddedToGame{player_id: added, team: "team_b"})

      assert %Game{roster: %{^alice => :team_a, ^added => :team_a}} =
               Game.apply(state, %PlayerAddedToGame{player_id: added, team: "team_a"})
    end

    test "a player added once is then rejected as already in the game" do
      added = Ecto.UUID.generate()

      state =
        Game.apply(%Game{}, %GameCreated{
          game_id: Ecto.UUID.generate(),
          season_id: Ecto.UUID.generate(),
          played_at: ~U[2026-04-01 00:00:00.000000Z],
          team_a: [Ecto.UUID.generate()],
          team_b: [],
          outcome: "draw"
        })

      cmd = %AddPlayerToGame{game_id: state.game_id, player_id: added, team: :team_b}

      state = Game.apply(state, Game.execute(state, cmd))

      assert {:error, :already_in_game} = Game.execute(state, cmd)
    end
  end

  describe "execute/2 with ChangeGame" do
    setup do
      alice = Ecto.UUID.generate()
      bob = Ecto.UUID.generate()
      carol = Ecto.UUID.generate()
      editor = Ecto.UUID.generate()
      played_at = ~U[2026-04-01 12:00:00.000000Z]

      state =
        Game.apply(%Game{}, %GameCreated{
          game_id: Ecto.UUID.generate(),
          season_id: Ecto.UUID.generate(),
          played_at: played_at,
          team_a: [alice],
          team_b: [bob],
          outcome: "team_a_won"
        })

      command = %ChangeGame{
        game_id: state.game_id,
        played_at: played_at,
        team_a: [alice],
        team_b: [bob],
        outcome: :team_a_won,
        changed_by: editor
      }

      %{
        state: state,
        command: command,
        alice: alice,
        bob: bob,
        carol: carol,
        editor: editor,
        played_at: played_at
      }
    end

    test "rejects when the game has never been created", %{command: command} do
      assert {:error, :not_found} = Game.execute(%Game{}, command)
    end

    test "emits nothing when nothing differs", %{state: state, command: command} do
      assert Game.execute(state, command) == []
    end

    test "emits GameOutcomeChanged for a new outcome", %{
      state: state,
      command: command,
      editor: editor
    } do
      assert [%GameOutcomeChanged{outcome: "draw", changed_by: ^editor} = event] =
               Game.execute(state, %{command | outcome: :draw})

      assert event.game_id == state.game_id
    end

    test "emits GameRescheduled for a new kickoff time", %{
      state: state,
      command: command,
      editor: editor
    } do
      played_at = ~U[2026-03-20 12:00:00.000000Z]

      assert [%GameRescheduled{played_at: ^played_at, changed_by: ^editor}] =
               Game.execute(state, %{command | played_at: played_at})
    end

    test "compares the kickoff time as an instant once the state was rebuilt from JSON", %{
      state: state,
      command: command,
      played_at: played_at
    } do
      # The event store hands the datetime back as the ISO string it stored.
      state = %{state | played_at: DateTime.to_iso8601(played_at)}

      assert Game.execute(state, command) == []
    end

    test "emits PlayerRemovedFromGame and PlayerAddedToGame, stamped with the target state", %{
      state: state,
      command: command,
      bob: bob,
      carol: carol
    } do
      played_at = ~U[2026-03-20 12:00:00.000000Z]
      command = %{command | team_b: [carol], outcome: :team_b_won, played_at: played_at}

      events = Game.execute(state, command)

      assert Enum.any?(events, &match?(%GameOutcomeChanged{outcome: "team_b_won"}, &1))
      assert Enum.any?(events, &match?(%GameRescheduled{played_at: ^played_at}, &1))

      assert [%PlayerRemovedFromGame{player_id: ^bob, team: "team_b"}] =
               Enum.filter(events, &match?(%PlayerRemovedFromGame{}, &1))

      assert [
               %PlayerAddedToGame{
                 player_id: ^carol,
                 team: "team_b",
                 outcome: "team_b_won",
                 played_at: ^played_at,
                 season_id: season_id
               }
             ] = Enum.filter(events, &match?(%PlayerAddedToGame{}, &1))

      assert season_id == state.season_id
    end

    test "moves a player to the other team with a removal and an addition", %{
      state: state,
      command: command,
      alice: alice,
      bob: bob
    } do
      command = %{command | team_a: [], team_b: [bob, alice]}

      events = Game.execute(state, command)

      assert [%PlayerRemovedFromGame{player_id: ^alice, team: "team_a"}] =
               Enum.filter(events, &match?(%PlayerRemovedFromGame{}, &1))

      assert [%PlayerAddedToGame{player_id: ^alice, team: "team_b"}] =
               Enum.filter(events, &match?(%PlayerAddedToGame{}, &1))
    end

    test "replaying the emitted events gives the target state, in either order", %{
      state: state,
      command: command,
      alice: alice,
      bob: bob,
      carol: carol
    } do
      command = %{command | team_a: [bob], team_b: [alice, carol], outcome: :draw}
      events = Game.execute(state, command)

      for ordered <- [events, Enum.reverse(events)] do
        replayed = Enum.reduce(ordered, state, &Game.apply(&2, &1))

        assert replayed.roster == %{bob => :team_a, alice => :team_b, carol => :team_b}
        assert replayed.outcome == "draw"
      end
    end
  end
end
