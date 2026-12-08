defmodule Fskick.Seasons do
  @moduledoc """
  Seasons context: write side dispatches commands through `Fskick.App`;
  read side queries the `Fskick.Seasons.Season` projection.
  """

  import Ecto.Query, only: [from: 2]

  alias Fskick.App
  alias Fskick.CQRS.Projection
  alias Fskick.Repo
  alias Fskick.Seasons.Commands.ActivateSeason
  alias Fskick.Seasons.Commands.ChangeSeason
  alias Fskick.Seasons.Commands.CreateSeason
  alias Fskick.Seasons.Season

  @doc """
  Create a new season with the given name.

  The season is inactive unless `activate: true` is given. In that case it is
  created and activated in one step, and any other currently-active season is
  deactivated by the `Fskick.Seasons.ProcessManagers.SoleActiveSeason` process
  manager before this returns.

  Returns `{:ok, %Season{}}` on success, or:
  - `{:error, %Ecto.Changeset{}}` when the name is blank/invalid or already taken
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def create_season(name, opts \\ []) do
    attrs = %{
      season_id: Ecto.UUID.generate(),
      name: name,
      activate: Keyword.get(opts, :activate, false)
    }

    with {:ok, %CreateSeason{} = command} <- CreateSeason.new(attrs) do
      activate? = command.activate == true
      previous = if(activate?, do: get_active_season())

      with :ok <- App.dispatch(command),
           :ok <- await_inactive(previous) do
        Projection.await(Season, command.season_id, match: &(&1.active == activate?))
      end
    end
  end

  @doc """
  Returns a changeset for the new-season form: checks the name (presence,
  availability) without dispatching anything.
  """
  def change_new_season(attrs \\ %{}) do
    CreateSeason.changeset(attrs)
  end

  @doc """
  Change an existing season: rename it and, with `"activate"` set, activate
  it. Both happen in one command, so they are stored together or not at all.

  `attrs` are raw form params (`"name"`, `"activate"`). An unchanged name and
  activating an already-active season are no-ops. As with `activate_season/1`,
  any other active season is deactivated before this returns.

  Returns `{:ok, %Season{}}` on success, or:
  - `{:error, %Ecto.Changeset{}}` when the name is blank or already taken
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def update_season(%Season{} = season, attrs) do
    with {:ok, %ChangeSeason{} = command} <- ChangeSeason.new(season, attrs),
         previous = season_to_replace(season, command),
         :ok <- App.dispatch(command),
         :ok <- await_inactive(previous) do
      Projection.await(Season, season.id,
        match: &(&1.name == command.name and (&1.active or not command.activate))
      )
    end
  end

  # The active season this change will deactivate: only an activation of a
  # so-far inactive season replaces one.
  defp season_to_replace(%Season{active: false}, %ChangeSeason{activate: true}) do
    get_active_season()
  end

  defp season_to_replace(%Season{}, %ChangeSeason{}), do: nil

  @doc """
  Returns a changeset for the edit-season form: checks the name without
  dispatching anything.
  """
  def change_season(%Season{} = season, attrs \\ %{}) do
    ChangeSeason.changeset(season, attrs)
  end

  @doc """
  Activate the season with the given name.

  Any other currently-active season is deactivated by the
  `Fskick.Seasons.ProcessManagers.SoleActiveSeason` process manager.
  Activating an already-active season is a silent no-op success.

  Returns `{:ok, %Season{}}` on success, or:
  - `{:error, :not_found}` if no season exists with that name
  - `{:error, :projection_timeout}` if the read model does not catch up in time
  - `{:error, reason}` for dispatch failures
  """
  def activate_season(name) when is_binary(name) do
    get_season_by_name(name) |> activate()
  end

  defp activate(nil), do: {:error, :not_found}
  defp activate(%Season{active: true} = season), do: {:ok, season}

  defp activate(%Season{} = target) do
    previous = get_active_season()

    with {:ok, %ActivateSeason{} = command} <- ActivateSeason.new(%{season_id: target.id}),
         :ok <- App.dispatch(command),
         :ok <- await_inactive(previous) do
      Projection.await(Season, target.id, match: & &1.active)
    end
  end

  @doc """
  Return the season with the given id, or `nil` if the id is unknown or not a
  UUID.
  """
  def get_season(id) when is_binary(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> Repo.get(Season, uuid)
      :error -> nil
    end
  end

  def get_season_by_name(name) when is_binary(name) do
    Repo.get_by(Season, name: name)
  end

  @doc """
  Return the currently-active season, or `nil` if none is active.
  """
  def get_active_season() do
    Repo.get_by(Season, active: true)
  end

  @doc """
  Return all seasons ordered by creation time (oldest first).
  """
  def list_seasons() do
    Repo.all(from s in Season, order_by: [asc: s.inserted_at])
  end

  defp await_inactive(nil), do: :ok

  defp await_inactive(%Season{id: id}) do
    case Projection.await(Season, id, match: &(not &1.active)) do
      {:ok, _} -> :ok
      error -> error
    end
  end
end
