defmodule Fskick.Seasons.Commands.ChangeSeason do
  @moduledoc """
  Command to change an existing season: rename it and, optionally, activate it.

  Structural validation lives here; the name rules are shared with
  `CreateSeason` through `Fskick.Seasons.SeasonName`, which ignores the
  season's own row when checking availability.
  State-dependent invariants (the season must exist) live in the aggregate,
  which also decides which events the change actually calls for.
  """

  use Ecto.Schema

  import Ecto.Changeset

  alias Fskick.Seasons.Season
  alias Fskick.Seasons.SeasonName

  @primary_key false
  embedded_schema do
    field :season_id, :binary_id
    field :name, :string
    field :activate, :boolean, default: false
  end

  @doc """
  Build a validated `%ChangeSeason{}` for `season` from raw attrs.

  Returns `{:ok, command}` or `{:error, changeset}`.
  """
  def new(%Season{} = season, attrs) do
    season
    |> changeset(attrs)
    |> apply_action(:update)
  end

  @doc """
  The changeset behind `new/2`, starting from the season's current name, so a
  form can validate input before anything is dispatched.
  """
  def changeset(%Season{} = season, attrs) do
    %__MODULE__{season_id: season.id, name: season.name}
    |> cast(attrs, [:name, :activate])
    |> SeasonName.validate()
  end
end
