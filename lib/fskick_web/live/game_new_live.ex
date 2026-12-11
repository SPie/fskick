defmodule FskickWeb.GameNewLive do
  @moduledoc """
  Records a new game: season, date, both teams and the outcome.

  The teams are held server-side (player ids in `@ids`, chips in streams)
  and merged into the form params on every validation, so they never travel
  as form inputs. Each team's search box belongs to its own small form
  (placed outside the game form and referenced through the input's `form`
  attribute), so typing searches and Enter adds the top match without
  submitting the game. The outcome is three radio inputs styled as toggle
  buttons; the panels preview how the game will look on `/games`.
  """

  use FskickWeb, :live_view

  alias Fskick.Games
  alias Fskick.Players
  alias Fskick.Seasons

  @teams %{"team_a" => :team_a, "team_b" => :team_b}

  def mount(params, _session, socket) do
    seasons = Seasons.list_seasons()

    season =
      Enum.find(seasons, &(&1.id == params["season"])) ||
        Seasons.get_active_season() || List.first(seasons)

    today = Date.utc_today()

    form_params = %{
      "season_id" => season && season.id,
      "played_at" => Date.to_iso8601(today)
    }

    {:ok,
     socket
     |> assign(
       seasons: seasons,
       today: today,
       params: form_params,
       ids: %{team_a: [], team_b: []},
       suggesting: %{team_a: false, team_b: false},
       submitted: false,
       form: to_form(Games.change_new_game(form_params), as: :game)
     )
     |> stream(:team_a, [])
     |> stream(:team_b, [])
     |> stream(:suggestions_team_a, [])
     |> stream(:suggestions_team_b, [])}
  end

  def handle_event("validate", %{"game" => params}, socket) do
    {:noreply, socket |> assign(:params, params) |> validate()}
  end

  def handle_event("search", %{"team" => team, "query" => query}, socket) do
    team = Map.fetch!(@teams, team)
    players = Players.search_players(query, exclude: all_ids(socket))

    {:noreply,
     socket
     |> stream(suggestions(team), players, reset: true)
     |> update(:suggesting, &Map.put(&1, team, players != []))}
  end

  # Enter in a search box. Searches again rather than trusting the shown
  # suggestions, which may lag behind the typed text by the debounce.
  def handle_event("add_top", %{"team" => team, "query" => query}, socket) do
    team = Map.fetch!(@teams, team)

    case Players.search_players(query, exclude: all_ids(socket), limit: 1) do
      [player] -> {:noreply, add_player(socket, team, player)}
      [] -> {:noreply, socket}
    end
  end

  def handle_event("add_player", %{"team" => team, "id" => id}, socket) do
    team = Map.fetch!(@teams, team)

    case Players.get_player(id) do
      nil -> {:noreply, socket}
      player -> {:noreply, add_player(socket, team, player)}
    end
  end

  def handle_event("remove_player", %{"team" => team, "id" => id}, socket) do
    team = Map.fetch!(@teams, team)

    {:noreply,
     socket
     |> update(:ids, &Map.update!(&1, team, fn ids -> List.delete(ids, id) end))
     |> stream_delete_by_dom_id(team, "#{team}-#{id}")
     |> validate()}
  end

  def handle_event("save", %{"game" => params}, socket) do
    socket = assign(socket, params: params, submitted: true)

    case Games.record_game(socket.assigns.current_scope, attrs(socket)) do
      {:ok, command} ->
        {:noreply,
         socket
         |> put_flash(:info, "Game recorded.")
         |> push_navigate(to: ~p"/games?#{[season: command.season_id]}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: :game))}

      # The event is stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Game recorded, it may take a moment to appear.")
         |> push_navigate(to: ~p"/games?#{[season: params["season_id"]]}")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "The game could not be recorded. Please try again.")}
    end
  end

  defp add_player(socket, team, player) do
    if player.id in all_ids(socket) do
      socket
    else
      socket
      |> update(:ids, &Map.update!(&1, team, fn ids -> ids ++ [player.id] end))
      |> stream_insert(team, player)
      |> stream(suggestions(team), [], reset: true)
      |> update(:suggesting, &Map.put(&1, team, false))
      |> push_event("game:player-added", %{team: team})
      |> validate()
    end
  end

  defp validate(socket) do
    form = socket |> attrs() |> Games.validate_new_game() |> to_form(as: :game)
    assign(socket, :form, form)
  end

  defp attrs(socket) do
    %{ids: ids, params: params} = socket.assigns
    Map.merge(params, %{"team_a" => ids.team_a, "team_b" => ids.team_b})
  end

  defp all_ids(socket), do: socket.assigns.ids.team_a ++ socket.assigns.ids.team_b

  defp suggestions(:team_a), do: :suggestions_team_a
  defp suggestions(:team_b), do: :suggestions_team_b

  def render(assigns) do
    assigns =
      assign(assigns,
        outcome: to_string(assigns.form[:outcome].value),
        season_id: assigns.form[:season_id].value
      )

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-4xl">
        <h1 class="mb-6 text-2xl font-bold">New game</h1>

        <%!-- Without a season the form could never be saved, and the season error would stay hidden. --%>
        <p :if={@seasons == []} id="no-seasons">
          There are no seasons yet.
          <.link navigate={~p"/seasons/new"} class="underline">Create a season</.link>
          first.
        </p>

        <.form
          :if={@seasons != []}
          for={@form}
          id="game_form"
          phx-change="validate"
          phx-submit="save"
        >
          <div class="grid gap-x-4 sm:grid-cols-2">
            <.input
              field={@form[:season_id]}
              type="select"
              label="Season"
              options={Enum.map(@seasons, &{&1.name <> if(&1.active, do: " ●", else: ""), &1.id})}
            />
            <.input
              field={@form[:played_at]}
              type="date"
              label="Date"
              max={Date.to_iso8601(@today)}
            />
          </div>

          <div class="mt-4 grid gap-4 sm:grid-cols-[1fr_auto_1fr]">
            <.team_panel
              team={:team_a}
              label="Team A"
              players={@streams.team_a}
              suggestions={@streams.suggestions_team_a}
              suggesting={@suggesting.team_a}
              result={result(@outcome, :team_a)}
              errors={if @submitted, do: @form[:team_a].errors, else: []}
            />

            <div class="flex items-center justify-center">
              <label
                id="outcome-draw"
                class={[
                  "flex cursor-pointer flex-col items-center gap-1 rounded-full border-2 px-6 py-4 transition",
                  "has-[input:focus-visible]:outline-2 has-[input:focus-visible]:outline-offset-2",
                  if(@outcome == "draw",
                    do: "selected border-sky-500 bg-sky-900/40",
                    else: "border-gray-500 hover:border-gray-300"
                  )
                ]}
              >
                <input
                  type="radio"
                  name="game[outcome]"
                  value="draw"
                  checked={@outcome == "draw"}
                  class="sr-only"
                />
                <span class="text-2xl" aria-hidden="true">🤝</span>
                <span class="font-semibold">Draw</span>
              </label>
            </div>

            <.team_panel
              team={:team_b}
              label="Team B"
              players={@streams.team_b}
              suggestions={@streams.suggestions_team_b}
              suggesting={@suggesting.team_b}
              result={result(@outcome, :team_b)}
              errors={if @submitted, do: @form[:team_b].errors, else: []}
            />
          </div>

          <p
            :for={msg <- if(@submitted, do: @form[:outcome].errors, else: [])}
            id="outcome-error"
            class="mt-3 flex items-center justify-center gap-2 text-sm text-error"
          >
            <.icon name="hero-exclamation-circle" class="size-5" />
            {if msg == {"can't be blank", [validation: :required]},
              do: "Choose the winner or a draw",
              else: translate_error(msg)}
          </p>

          <div class="mt-6 flex gap-2">
            <.button variant="link" phx-disable-with="Saving...">Save</.button>
            <.button variant="link" navigate={~p"/games?#{[season: @season_id]}"}>Cancel</.button>
          </div>
        </.form>

        <%!-- Targets of the search inputs' `form` attribute; must not nest in #game_form. --%>
        <form :if={@seasons != []} id="team_a-search" phx-change="search" phx-submit="add_top">
          <input type="hidden" name="team" value="team_a" />
        </form>
        <form :if={@seasons != []} id="team_b-search" phx-change="search" phx-submit="add_top">
          <input type="hidden" name="team" value="team_b" />
        </form>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".TeamSearch">
        export default {
          mounted() {
            this.handleEvent("game:player-added", ({team}) => {
              if (this.el.dataset.team === team) {
                this.el.value = ""
                this.el.focus()
              }
            })
          }
        }
      </script>
    </Layouts.app>
    """
  end

  attr :team, :atom, required: true
  attr :label, :string, required: true
  attr :players, :any, required: true, doc: "the team's chip stream"
  attr :suggestions, :any, required: true, doc: "the team's suggestion stream"
  attr :suggesting, :boolean, required: true
  attr :result, :atom, values: [:won, :lost, :draw, nil], required: true
  attr :errors, :list, required: true

  defp team_panel(assigns) do
    ~H"""
    <section
      id={"#{@team}-panel"}
      class={[
        "flex flex-col gap-3 rounded-lg border-2 p-4 transition",
        @result == :won && "winner border-green-600 bg-green-900/40",
        @result == :lost && "loser border-gray-500 opacity-60 hover:opacity-100",
        @result == :draw && "border-sky-500 bg-sky-900/20",
        @result == nil && "border-gray-500"
      ]}
    >
      <h2 class="text-lg font-semibold">
        <span :if={@result == :won} aria-hidden="true">🏆</span> {@label}
      </h2>

      <ul id={"#{@team}-players"} phx-update="stream" class="flex min-h-8 flex-wrap gap-2">
        <li id={"#{@team}-empty"} class="hidden text-sm opacity-60 only:block">No players yet</li>
        <li
          :for={{dom_id, player} <- @players}
          id={dom_id}
          class="flex items-center gap-1 rounded-full bg-gray-700 py-1 pr-1 pl-3"
        >
          {player.name}
          <button
            type="button"
            phx-click="remove_player"
            phx-value-team={@team}
            phx-value-id={player.id}
            aria-label={"Remove #{player.name}"}
            class="rounded-full p-0.5 hover:bg-gray-500"
          >
            <.icon name="hero-x-mark" class="size-4" />
          </button>
        </li>
      </ul>

      <div class="relative">
        <input
          id={"#{@team}-query"}
          type="search"
          name="query"
          form={"#{@team}-search"}
          placeholder="Add player…"
          autocomplete="off"
          phx-debounce="150"
          phx-hook=".TeamSearch"
          data-team={@team}
          class="input w-full"
        />
        <ul
          id={"#{@team}-suggestions"}
          phx-update="stream"
          class={[
            "absolute z-10 mt-1 w-full overflow-hidden rounded-md border border-gray-500 bg-gray-900 shadow-lg",
            !@suggesting && "hidden"
          ]}
        >
          <li :for={{dom_id, player} <- @suggestions} id={dom_id}>
            <button
              type="button"
              phx-click="add_player"
              phx-value-team={@team}
              phx-value-id={player.id}
              class="w-full px-3 py-2 text-left hover:bg-gray-700"
            >
              {player.name}
            </button>
          </li>
        </ul>
      </div>

      <p :for={msg <- @errors} class="flex items-center gap-2 text-sm text-error">
        <.icon name="hero-exclamation-circle" class="size-5" />
        {translate_error(msg)}
      </p>

      <label
        id={"outcome-#{@team}"}
        class={[
          "mt-auto flex cursor-pointer items-center justify-center gap-2 rounded-md border-2 px-4 py-2 font-semibold transition",
          "has-[input:focus-visible]:outline-2 has-[input:focus-visible]:outline-offset-2",
          if(@result == :won,
            do: "selected border-green-500 bg-green-700/60",
            else: "border-gray-500 hover:border-green-500"
          )
        ]}
      >
        <input
          type="radio"
          name="game[outcome]"
          value={"#{@team}_won"}
          checked={@result == :won}
          class="sr-only"
        />
        <span aria-hidden="true">🏆</span> {@label} won
      </label>
    </section>
    """
  end

  defp result("draw", _team), do: :draw
  defp result("team_a_won", :team_a), do: :won
  defp result("team_b_won", :team_b), do: :won
  defp result("", _team), do: nil
  defp result(_outcome, _team), do: :lost
end
