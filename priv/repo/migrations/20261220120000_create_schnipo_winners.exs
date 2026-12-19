defmodule Fskick.Repo.Migrations.CreateSchnipoWinners do
  use Ecto.Migration

  def change() do
    create table(:schnipo_winners, primary_key: false) do
      add :year, :integer, primary_key: true
      add :won_on, :date, null: false
      add :player_ids, {:array, :uuid}, null: false, default: []
      add :created_at, :utc_datetime_usec, null: false
    end
  end
end
