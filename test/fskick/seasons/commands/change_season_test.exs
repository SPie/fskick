defmodule Fskick.Seasons.Commands.ChangeSeasonTest do
  use Fskick.DataCase, async: false

  alias Fskick.Seasons
  alias Fskick.Seasons.Commands.ChangeSeason

  setup do
    {:ok, season} = Seasons.create_season("2026")
    %{season: season}
  end

  describe "new/2" do
    test "takes the season id from the season, never from the attrs", %{season: season} do
      attrs = %{"name" => "2027", "season_id" => Ecto.UUID.generate()}

      assert {:ok, %ChangeSeason{name: "2027", activate: false} = command} =
               ChangeSeason.new(season, attrs)

      assert command.season_id == season.id
    end

    test "keeps the current name when none is given", %{season: season} do
      assert {:ok, %ChangeSeason{name: "2026", activate: true}} =
               ChangeSeason.new(season, %{"activate" => "true"})
    end

    test "trims the name and accepts the season's own name", %{season: season} do
      assert {:ok, %ChangeSeason{name: "2026"}} = ChangeSeason.new(season, %{"name" => " 2026 "})
    end

    test "rejects a blank name", %{season: season} do
      assert {:error, changeset} = ChangeSeason.new(season, %{"name" => "   "})
      assert "can't be blank" in errors_on(changeset).name
    end

    test "rejects a name another season has", %{season: season} do
      {:ok, _} = Seasons.create_season("2025")

      assert {:error, changeset} = ChangeSeason.new(season, %{"name" => " 2025 "})
      assert "has already been taken" in errors_on(changeset).name
    end
  end
end
