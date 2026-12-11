defmodule FskickWeb.Components.SeasonSelect do
  @moduledoc """
  Season dropdown shared by `FskickWeb.HomeLive` and `FskickWeb.GamesLive`.
  Marks the active season with a " ●" suffix (plain text, since a native
  `<select>` cannot style part of an option) and emits `phx-change` with
  `%{"season" => id}`, handled by the enclosing LiveView.
  """
  use Phoenix.Component

  attr :seasons, :list, required: true
  attr :selected, :any, required: true, doc: "the selected season, or nil"
  attr :change_event, :string, default: "change_season"

  def season_select(assigns) do
    ~H"""
    <form class="inline" phx-change={@change_event}>
      <select name="season" class="bg-gray-900">
        <option
          :for={s <- @seasons}
          value={s.id}
          selected={@selected && s.id == @selected.id}
        >
          {s.name}{if s.active, do: " ●"}
        </option>
      </select>
    </form>
    """
  end
end
