defmodule FskickWeb.SeasonEditLive do
  use FskickWeb, :live_view

  alias Fskick.Seasons

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    case Seasons.get_season(id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Season not found.")
         |> push_navigate(to: ~p"/")}

      season ->
        {:ok,
         assign(socket,
           season: season,
           form: to_form(Seasons.change_season(season), as: :season),
           active_season: Seasons.get_active_season()
         )}
    end
  end

  @impl true
  def handle_event("validate", %{"season" => params}, socket) do
    form =
      socket.assigns.season
      |> Seasons.change_season(params)
      |> Map.put(:action, :validate)
      |> to_form(as: :season)

    {:noreply, assign(socket, form: form)}
  end

  def handle_event("save", %{"season" => params}, socket) do
    season = socket.assigns.season

    case Seasons.update_season(season, params) do
      {:ok, season} ->
        {:noreply,
         socket
         |> put_flash(:info, "Season updated.")
         |> push_navigate(to: ~p"/?#{[season: season.id]}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: :season))}

      # The events are stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Season updated, it may take a moment to show.")
         |> push_navigate(to: ~p"/?#{[season: season.id]}")}

      {:error, _reason} ->
        {:noreply,
         put_flash(socket, :error, "The season could not be updated. Please try again.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-md">
        <h1 class="text-2xl font-bold mb-6">Edit season</h1>

        <.form for={@form} id="season_form" phx-change="validate" phx-submit="save">
          <.input field={@form[:name]} type="text" label="Name" phx-debounce="300" />

          <p :if={@season.active} id="active-note" class="text-sm opacity-70">
            This is the active season. New games are recorded in it.
          </p>

          <div :if={!@season.active}>
            <.input field={@form[:activate]} type="checkbox" label="Activate this season" />
            <p id="activate-hint" class="text-sm opacity-70">
              New games are recorded in the active season.
              <span :if={@active_season}>This replaces {@active_season.name}.</span>
            </p>
          </div>

          <div class="flex gap-2 mt-4">
            <.button variant="link" phx-disable-with="Saving...">Save</.button>
            <.button variant="link" navigate={~p"/?#{[season: @season.id]}"}>Cancel</.button>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
