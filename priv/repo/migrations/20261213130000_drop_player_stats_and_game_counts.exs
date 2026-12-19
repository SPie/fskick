defmodule Fskick.Repo.Migrations.DropPlayerStatsAndGameCounts do
  use Ecto.Migration

  # Standings and game counts are derived from `player_results` and `games`
  # now. Release A stopped reading and writing both tables; this removes
  # them together with the retired projector's position.
  def up() do
    drop table(:player_stats)
    drop table(:game_counts)

    execute "DELETE FROM projection_versions WHERE projection_name = 'Fskick.Games.Projectors.PlayerStats.v2'"
  end

  # Nothing could refill the tables: their projector no longer exists.
  def down() do
    raise Ecto.MigrationError,
      message:
        "irreversible: redeploy the release from before this change " <>
          "(it replays the PlayerStats projector) to get player_stats and game_counts back"
  end
end
