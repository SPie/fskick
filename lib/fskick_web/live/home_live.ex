defmodule FskickWeb.HomeLive do
  use FskickWeb, :live_view
  import FskickWeb.Components.PlayerStatsTable

  alias Fskick.Games
  alias Fskick.Players
  alias Fskick.Seasons

  @allowed_sorts ~w(points wins games win_ratio)

  def mount(params, _session, socket) do
    seasons = Seasons.list_seasons()

    # `?season=<id>` preselects a season (used after creating or editing one); anything
    # unknown falls back to the active season.
    selected_season =
      Enum.find(seasons, &(&1.id == params["season"])) ||
        Seasons.get_active_season() || List.first(seasons)

    {:ok,
     socket
     |> assign(seasons: seasons, selected_season: selected_season, sort: :points)
     |> load_stats()}
  end

  def handle_event("change_season", %{"season" => uuid}, socket) do
    case Enum.find(socket.assigns.seasons, &(&1.id == uuid)) do
      nil -> {:noreply, socket}
      season -> {:noreply, socket |> assign(:selected_season, season) |> load_stats()}
    end
  end

  def handle_event("sort", %{"sort" => key}, socket) when key in @allowed_sorts do
    {:noreply,
     socket
     |> assign(:sort, String.to_existing_atom(key))
     |> load_stats()}
  end

  defp load_stats(socket) do
    case socket.assigns.selected_season do
      nil ->
        assign(socket, stats: [], games_count: 0)

      season ->
        stats = Players.list_player_stats(season_id: season.id, sort: socket.assigns.sort)
        assign(socket, stats: stats, games_count: Games.season_game_count(season.id))
    end
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="relative flex items-center justify-center">
        <h2 class="text-center text-md md:text-2xl font-bold">
          Season
          <form :if={@seasons != []} class="inline" phx-change="change_season">
            <select name="season" class="bg-gray-900">
              <option
                :for={s <- @seasons}
                value={s.id}
                selected={@selected_season && s.id == @selected_season.id}
              >
                {s.name}{if s.active, do: " ●"}
              </option>
            </select>
          </form>
        </h2>
        <%= if @current_scope do %>
          <div class="absolute right-0 flex gap-2">
            <.button
              :if={@selected_season}
              id="edit-season"
              variant="link"
              navigate={~p"/seasons/#{@selected_season.id}/edit"}
            >
              <.icon name="hero-pencil" class="size-4" /> Edit
            </.button>
            <.button id="new-season" variant="link" navigate={~p"/seasons/new"}>
              <.icon name="hero-plus" class="size-4" /> New season
            </.button>
          </div>
        <% end %>
      </div>

      <div>
        <.player_stats_table
          stats={@stats}
          games_count={@games_count}
          sort={@sort}
          highlight_player_id={highlight_id(@current_scope)}
        />
      </div>
    </Layouts.app>
    """
  end
end
