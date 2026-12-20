defmodule FskickWeb.GamesLive do
  @moduledoc """
  Read-only overview of a season's games, newest first: one card per game
  with its date, both rosters and the outcome. The season dropdown mirrors
  `FskickWeb.HomeLive`, including `?season=<id>` preselection.
  """

  use FskickWeb, :live_view
  import FskickWeb.Components.SeasonSelect

  alias Fskick.Games
  alias Fskick.Seasons

  def mount(params, _session, socket) do
    seasons = Seasons.list_seasons()

    # `?season=<id>` preselects a season; anything unknown falls back to the active season.
    selected_season =
      Enum.find(seasons, &(&1.id == params["season"])) ||
        Seasons.get_active_season() || List.first(seasons)

    {:ok,
     socket
     |> assign(seasons: seasons, selected_season: selected_season)
     |> load_games()}
  end

  def handle_event("change_season", %{"season" => uuid}, socket) do
    case Enum.find(socket.assigns.seasons, &(&1.id == uuid)) do
      nil -> {:noreply, socket}
      season -> {:noreply, socket |> assign(:selected_season, season) |> load_games()}
    end
  end

  defp load_games(socket) do
    games =
      case socket.assigns.selected_season do
        nil -> []
        season -> Games.list_season_games(season.id)
      end

    socket
    |> assign(:games_count, length(games))
    |> stream(:games, games, reset: true)
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div :if={@seasons != []} class="flex flex-col items-center gap-1">
        <div class="relative flex w-full items-center justify-center">
          <h2 class="text-center text-md md:text-2xl font-bold">
            Season <.season_select seasons={@seasons} selected={@selected_season} />
          </h2>
          <div :if={@current_scope && @selected_season} class="absolute right-0">
            <.button
              id="new-game"
              variant="link"
              navigate={~p"/games/new?#{[season: @selected_season.id]}"}
            >
              <.icon name="hero-plus" class="size-4" /> New game
            </.button>
          </div>
        </div>
        <p :if={@games_count > 0} id="games-count" class="text-sm">
          {@games_count} {if @games_count == 1, do: "game", else: "games"}
        </p>
      </div>

      <div id="games" phx-update="stream" class="mx-auto mt-6 flex max-w-3xl flex-col gap-4">
        <div
          :for={{dom_id, game} <- @streams.games}
          id={dom_id}
          class="rounded-lg border border-gray-500"
        >
          <div class="relative border-b border-gray-500 py-2 text-center font-bold">
            {Calendar.strftime(game.played_at, "%d.%m.%Y")}
            <span :if={game.outcome == "draw"} class="draw ml-2 font-normal">
              Draw
            </span>
            <.link
              :if={@current_scope}
              id={"edit-#{game.id}"}
              navigate={~p"/games/#{game.id}/edit"}
              aria-label="Edit game"
              class="absolute top-1/2 right-3 -translate-y-1/2 font-normal opacity-70 hover:opacity-100"
            >
              <.icon name="hero-pencil-square" class="size-4" />
            </.link>
          </div>
          <div class="grid grid-cols-1 sm:grid-cols-2">
            <.team
              label="Team A"
              players={Games.team_players(game, :team_a)}
              result={result(game.outcome, :team_a)}
            />
            <.team
              label="Team B"
              players={Games.team_players(game, :team_b)}
              result={result(game.outcome, :team_b)}
              class="border-t border-gray-500 sm:border-t-0 sm:border-l"
            />
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  attr :players, :list, required: true
  attr :result, :atom, values: [:won, :lost, :draw], required: true
  attr :class, :string, default: nil

  defp team(assigns) do
    ~H"""
    <div class={[
      "team p-3",
      @result == :won && "winner bg-green-900/40",
      @result == :lost && "loser opacity-60",
      @class
    ]}>
      <div class="mb-1 font-semibold">
        <span :if={@result == :won}>🏆</span> {@label}
      </div>
      <ul>
        <li :for={player <- @players}>
          <.link navigate={~p"/players/#{player.id}"} class="underline">{player.name}</.link>
        </li>
        <li :if={@players == []}>—</li>
      </ul>
    </div>
    """
  end

  defp result("draw", _team), do: :draw
  defp result("team_a_won", :team_a), do: :won
  defp result("team_b_won", :team_b), do: :won
  defp result(_outcome, _team), do: :lost
end
