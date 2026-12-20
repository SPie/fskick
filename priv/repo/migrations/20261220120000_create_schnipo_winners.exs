defmodule Fskick.Repo.Migrations.CreateSchnipoWinners do
  use Ecto.Migration

  def change() do
    create table(:schnipo_winners, primary_key: false) do
      add :year, :integer, primary_key: true
      add :won_on, :date, null: false
      add :created_at, :utc_datetime_usec, null: false
    end

    create table(:schnipo_winner_players, primary_key: false) do
      add :year, :integer, primary_key: true
      add :player_id, :uuid, primary_key: true
    end
  end
end
