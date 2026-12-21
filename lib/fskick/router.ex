defmodule Fskick.Router do
  use Commanded.Commands.Router

  alias Fskick.Games.Aggregates.Game
  alias Fskick.Games.Commands.AddPlayerToGame
  alias Fskick.Games.Commands.ChangeGame
  alias Fskick.Games.Commands.CreateGame
  alias Fskick.Games.Commands.DeleteGame
  alias Fskick.Players.Aggregates.Player
  alias Fskick.Players.Commands.ChangePlayer
  alias Fskick.Players.Commands.CreatePlayer
  alias Fskick.Players.Commands.RenamePlayer
  alias Fskick.Schnipo.Aggregates.Winners
  alias Fskick.Schnipo.Commands.ChangeSchnipoEntry
  alias Fskick.Schnipo.Commands.DeleteSchnipoEntry
  alias Fskick.Schnipo.Commands.RecordWinners
  alias Fskick.Seasons.Aggregates.Season
  alias Fskick.Seasons.Commands.ActivateSeason
  alias Fskick.Seasons.Commands.ChangeSeason
  alias Fskick.Seasons.Commands.CreateSeason
  alias Fskick.Seasons.Commands.DeactivateSeason
  alias Fskick.Users.Aggregates.User
  alias Fskick.Users.Commands.ChangeUser
  alias Fskick.Users.Commands.ChangeUserEmail
  alias Fskick.Users.Commands.ChangeUserPassword
  alias Fskick.Users.Commands.DeleteUserData
  alias Fskick.Users.Commands.LogInUser
  alias Fskick.Users.Commands.LogOutUser
  alias Fskick.Users.Commands.RegisterUser
  alias Fskick.Users.Commands.ResetUserPassword

  identify(Player, by: :player_id, prefix: "player-")
  dispatch([CreatePlayer, RenamePlayer, ChangePlayer], to: Player)

  identify(Season, by: :season_id, prefix: "season-")
  dispatch([CreateSeason, ChangeSeason, ActivateSeason, DeactivateSeason], to: Season)

  identify(Game, by: :game_id, prefix: "game-")
  dispatch([CreateGame, AddPlayerToGame, ChangeGame, DeleteGame], to: Game)

  identify(Winners, by: :year, prefix: "schnipo-")
  dispatch([RecordWinners, ChangeSchnipoEntry, DeleteSchnipoEntry], to: Winners)

  identify(User, by: :user_id, prefix: "user-")

  dispatch(
    [
      RegisterUser,
      DeleteUserData,
      LogInUser,
      LogOutUser,
      ChangeUserEmail,
      ChangeUserPassword,
      ResetUserPassword,
      ChangeUser
    ],
    to: User
  )
end
