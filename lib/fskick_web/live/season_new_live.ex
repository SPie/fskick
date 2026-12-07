defmodule FskickWeb.SeasonNewLive do
  use FskickWeb, :live_view

  alias Fskick.Seasons

  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       form: to_form(Seasons.change_new_season(), as: :season),
       active_season: Seasons.get_active_season()
     )}
  end

  def handle_event("validate", %{"season" => params}, socket) do
    form =
      params
      |> Seasons.change_new_season()
      |> Map.put(:action, :validate)
      |> to_form(as: :season)

    {:noreply, assign(socket, form: form)}
  end

  def handle_event("save", %{"season" => params}, socket) do
    case Seasons.create_season(params["name"], activate: params["activate"] == "true") do
      {:ok, season} ->
        {:noreply,
         socket
         |> put_flash(:info, "Season created.")
         |> push_navigate(to: ~p"/?#{[season: season.id]}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: :season))}

      # The events are stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Season created, it may take a moment to appear.")
         |> push_navigate(to: ~p"/")}

      {:error, _reason} ->
        {:noreply,
         put_flash(socket, :error, "The season could not be created. Please try again.")}
    end
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-md">
        <h1 class="text-2xl font-bold mb-6">New season</h1>

        <.form for={@form} id="season_form" phx-change="validate" phx-submit="save">
          <.input field={@form[:name]} type="text" label="Name" phx-debounce="300" />
          <.input field={@form[:activate]} type="checkbox" label="Activate this season" />
          <p id="activate-hint" class="text-sm opacity-70">
            New games are recorded in the active season.
            <span :if={@active_season}>This replaces {@active_season.name}.</span>
          </p>

          <div class="flex gap-2 mt-4">
            <.button variant="link" phx-disable-with="Saving...">Save</.button>
            <.button variant="link" navigate={~p"/"}>Cancel</.button>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
