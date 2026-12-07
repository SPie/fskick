defmodule Fskick.Seasons.Aggregates.Season do
  @moduledoc """
  Season aggregate root. Enforces state-dependent invariants only —
  structural validation lives on the command.
  """

  alias Fskick.Seasons.Aggregates.Season
  alias Fskick.Seasons.Commands.ActivateSeason
  alias Fskick.Seasons.Commands.ChangeSeason
  alias Fskick.Seasons.Commands.CreateSeason
  alias Fskick.Seasons.Commands.DeactivateSeason
  alias Fskick.Seasons.Events.SeasonActivated
  alias Fskick.Seasons.Events.SeasonCreated
  alias Fskick.Seasons.Events.SeasonDeactivated
  alias Fskick.Seasons.Events.SeasonRenamed

  defstruct [:season_id, :name, :active]

  # Creating and activating in one command keeps both events in one append,
  # so a season can never end up created but not activated. The activation
  # stays its own event because `SoleActiveSeason` reacts to it.
  def execute(%Season{season_id: nil}, %CreateSeason{season_id: id, name: name, activate: true}) do
    [
      %SeasonCreated{season_id: id, name: name, active: false},
      %SeasonActivated{season_id: id}
    ]
  end

  def execute(%Season{season_id: nil}, %CreateSeason{season_id: id, name: name}) do
    %SeasonCreated{season_id: id, name: name, active: false}
  end

  def execute(%Season{}, %CreateSeason{}) do
    {:error, :already_created}
  end

  def execute(%Season{season_id: nil}, %ActivateSeason{}) do
    {:error, :not_found}
  end

  def execute(%Season{active: true}, %ActivateSeason{}) do
    {:error, :already_active}
  end

  def execute(%Season{season_id: id}, %ActivateSeason{}) do
    %SeasonActivated{season_id: id}
  end

  def execute(%Season{season_id: nil}, %DeactivateSeason{}) do
    {:error, :not_found}
  end

  def execute(%Season{active: false}, %DeactivateSeason{}) do
    {:error, :already_inactive}
  end

  def execute(%Season{season_id: id}, %DeactivateSeason{}) do
    %SeasonDeactivated{season_id: id}
  end

  def execute(%Season{season_id: nil}, %ChangeSeason{}) do
    {:error, :not_found}
  end

  # Emits only the events the change calls for, in one append: an unchanged
  # name or an already-active season produces nothing. The activation is the
  # same event `ActivateSeason` emits, so `SoleActiveSeason` reacts to it.
  def execute(%Season{season_id: id} = season, %ChangeSeason{name: name, activate: activate}) do
    renamed = if(name != season.name, do: [%SeasonRenamed{season_id: id, name: name}], else: [])

    activated =
      if(activate == true and season.active != true,
        do: [%SeasonActivated{season_id: id}],
        else: []
      )

    renamed ++ activated
  end

  def apply(%Season{} = state, %SeasonCreated{season_id: id, name: name, active: active}) do
    %Season{state | season_id: id, name: name, active: active}
  end

  def apply(%Season{} = state, %SeasonRenamed{name: name}) do
    %Season{state | name: name}
  end

  def apply(%Season{} = state, %SeasonActivated{}) do
    %Season{state | active: true}
  end

  def apply(%Season{} = state, %SeasonDeactivated{}) do
    %Season{state | active: false}
  end
end
