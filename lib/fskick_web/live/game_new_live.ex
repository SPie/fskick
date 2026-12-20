defmodule FskickWeb.GameNewLive do
  @moduledoc """
  Records a new game: season, date, both teams and the outcome.

  Each team is a `FskickWeb.Components.PlayerPicker`; its player ids are
  kept in `@ids` (reported by the picker) and merged into the form params on
  every validation, so they never travel as form inputs. The outcome is three
  radio inputs styled as toggle buttons; the panels preview how the game will
  look on `/games`.
  """

  use FskickWeb, :live_view

  alias Fskick.Games
  alias Fskick.Seasons
  alias FskickWeb.Components.PlayerPicker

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
       submitted: false,
       form: to_form(Games.change_new_game(form_params), as: :game)
     )}
  end

  def handle_event("validate", %{"game" => params}, socket) do
    {:noreply, socket |> assign(:params, params) |> validate()}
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

  # A team's picker reports its chosen players.
  def handle_info({PlayerPicker, id, ids}, socket) do
    team = Map.fetch!(@teams, id)
    {:noreply, socket |> update(:ids, &Map.put(&1, team, ids)) |> validate()}
  end

  defp validate(socket) do
    form = socket |> attrs() |> Games.validate_new_game() |> to_form(as: :game)
    assign(socket, :form, form)
  end

  defp attrs(socket) do
    %{ids: ids, params: params} = socket.assigns
    Map.merge(params, %{"team_a" => ids.team_a, "team_b" => ids.team_b})
  end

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
              exclude={@ids.team_b}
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
              exclude={@ids.team_a}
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
      </div>
    </Layouts.app>
    """
  end

  attr :team, :atom, required: true
  attr :label, :string, required: true
  attr :exclude, :list, required: true, doc: "player ids that cannot join this team"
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

      <.live_component module={PlayerPicker} id={to_string(@team)} exclude={@exclude} />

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
