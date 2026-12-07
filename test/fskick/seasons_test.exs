defmodule Fskick.SeasonsTest do
  use Fskick.DataCase

  alias Fskick.Seasons
  alias Fskick.Seasons.Season

  describe "create_season/1" do
    test "creates a season and projects it to the read model" do
      assert {:ok, %Season{name: "2026", id: id, active: false}} =
               Seasons.create_season("2026")

      assert is_binary(id)
      assert Seasons.get_season_by_name("2026")
    end

    test "creates the season as inactive" do
      assert {:ok, %Season{active: false}} = Seasons.create_season("2026")
    end

    test "trims surrounding whitespace from the name" do
      assert {:ok, %Season{name: "2026"}} = Seasons.create_season("  2026  ")
    end

    test "rejects duplicate names" do
      assert {:ok, _} = Seasons.create_season("2026")
      assert {:error, %Ecto.Changeset{} = changeset} = Seasons.create_season("2026")
      assert "has already been taken" in errors_on(changeset).name
    end

    test "rejects duplicate names after trimming" do
      assert {:ok, _} = Seasons.create_season("2026")
      assert {:error, %Ecto.Changeset{} = changeset} = Seasons.create_season("  2026  ")
      assert "has already been taken" in errors_on(changeset).name
    end

    test "rejects blank name" do
      assert {:error, %Ecto.Changeset{}} = Seasons.create_season("")
      assert {:error, %Ecto.Changeset{}} = Seasons.create_season("   ")
    end
  end

  describe "create_season/2 with activate: true" do
    test "creates the season as active" do
      assert {:ok, %Season{name: "2026", active: true} = season} =
               Seasons.create_season("2026", activate: true)

      assert Seasons.get_active_season().id == season.id
    end

    test "deactivates the previously active season" do
      {:ok, previous} = Seasons.create_season("2025", activate: true)

      assert {:ok, %Season{active: true} = season} =
               Seasons.create_season("2026", activate: true)

      refute Seasons.get_season_by_name(previous.name).active
      assert Seasons.get_active_season().id == season.id
    end

    test "leaves the active season alone when the name is taken" do
      {:ok, active} = Seasons.create_season("2025", activate: true)

      assert {:error, %Ecto.Changeset{}} = Seasons.create_season("2025", activate: true)
      assert Seasons.get_active_season().id == active.id
    end
  end

  describe "update_season/2" do
    test "renames the season, trimming the name" do
      {:ok, season} = Seasons.create_season("2026")

      assert {:ok, %{name: "Spring 2026", active: false}} =
               Seasons.update_season(season, %{"name" => " Spring 2026 "})

      assert Seasons.get_season(season.id).name == "Spring 2026"
    end

    test "activates the season and deactivates the previous one" do
      {:ok, previous} = Seasons.create_season("2025", activate: true)
      {:ok, target} = Seasons.create_season("2026")

      assert {:ok, %{name: "2026", active: true}} =
               Seasons.update_season(target, %{"name" => "2026", "activate" => "true"})

      assert Seasons.get_active_season().id == target.id
      refute Seasons.get_season(previous.id).active
    end

    test "renames and activates in one step" do
      {:ok, season} = Seasons.create_season("2026")

      assert {:ok, %{name: "2027", active: true}} =
               Seasons.update_season(season, %{"name" => "2027", "activate" => "true"})
    end

    test "accepts an unchanged submission" do
      {:ok, season} = Seasons.create_season("2026", activate: true)

      assert {:ok, %{name: "2026", active: true}} =
               Seasons.update_season(season, %{"name" => " 2026 ", "activate" => "true"})
    end

    test "rejects a blank name and a name another season has" do
      {:ok, _} = Seasons.create_season("2025")
      {:ok, season} = Seasons.create_season("2026")

      assert {:error, changeset} = Seasons.update_season(season, %{"name" => "  "})
      assert "can't be blank" in errors_on(changeset).name

      assert {:error, changeset} = Seasons.update_season(season, %{"name" => "2025"})
      assert "has already been taken" in errors_on(changeset).name
    end
  end

  describe "get_season/1" do
    test "returns nil for unknown and malformed ids" do
      assert Seasons.get_season(Ecto.UUID.generate()) == nil
      assert Seasons.get_season("nonsense") == nil
    end
  end

  describe "list_seasons/0" do
    test "returns an empty list when no seasons exist" do
      assert Seasons.list_seasons() == []
    end

    test "returns all seasons ordered by inserted_at ascending" do
      {:ok, first} = Seasons.create_season("2024")
      {:ok, second} = Seasons.create_season("2025")
      {:ok, third} = Seasons.create_season("2026")

      assert [^first, ^second, ^third] = Seasons.list_seasons()
    end
  end
end
