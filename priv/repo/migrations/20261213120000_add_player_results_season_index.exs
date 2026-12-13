defmodule Fskick.Repo.Migrations.AddPlayerResultsSeasonIndex do
  use Ecto.Migration

  def change() do
    create index(:player_results, [:season_id, :player_id])
  end
end
