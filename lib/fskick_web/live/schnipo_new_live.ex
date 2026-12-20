defmodule FskickWeb.SchnipoNewLive do
  @moduledoc """
  Records a year's Schnipo winners: a date and the winning players.

  The winners are chosen with a `FskickWeb.Components.PlayerPicker`, which
  reports their ids; they are kept in `@ids` and merged into the params on
  every validation.
  """

  use FskickWeb, :live_view

  alias Fskick.Schnipo
  alias FskickWeb.Components.PlayerPicker

  def mount(_params, _session, socket) do
    today = Date.utc_today()
    params = %{"won_on" => Date.to_iso8601(today)}

    {:ok,
     socket
     |> assign(
       today: today,
       params: params,
       ids: [],
       submitted: false,
       form: to_form(Schnipo.change_new_winners(params), as: :schnipo)
     )}
  end

  def handle_event("validate", %{"schnipo" => params}, socket) do
    {:noreply, socket |> assign(:params, params) |> validate()}
  end

  def handle_event("save", %{"schnipo" => params}, socket) do
    socket = assign(socket, params: params, submitted: true)

    case Schnipo.record_winners(socket.assigns.current_scope, attrs(socket)) do
      {:ok, _entry} ->
        {:noreply,
         socket
         |> put_flash(:info, "Schnipo winners recorded.")
         |> push_navigate(to: ~p"/schnipo")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: :schnipo))}

      # The event is stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Winners recorded, it may take a moment to appear.")
         |> push_navigate(to: ~p"/schnipo")}

      {:error, _reason} ->
        {:noreply,
         put_flash(socket, :error, "The winners could not be recorded. Please try again.")}
    end
  end

  # The picker reports the chosen players.
  def handle_info({PlayerPicker, "winners", ids}, socket) do
    {:noreply, socket |> assign(:ids, ids) |> validate()}
  end

  defp validate(socket) do
    form = socket |> attrs() |> Schnipo.validate_new_winners() |> to_form(as: :schnipo)
    assign(socket, :form, form)
  end

  defp attrs(socket), do: Map.put(socket.assigns.params, "player_ids", socket.assigns.ids)

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-xl">
        <h1 class="mb-6 text-2xl font-bold">Add Schnipo winners</h1>

        <.form for={@form} id="schnipo_form" phx-change="validate" phx-submit="save">
          <.input field={@form[:won_on]} type="date" label="Date" max={Date.to_iso8601(@today)} />

          <section
            id="winners-panel"
            class="mt-4 flex flex-col gap-3 rounded-lg border-2 border-gray-500 p-4"
          >
            <h2 class="text-lg font-semibold">Winners</h2>

            <.live_component module={PlayerPicker} id="winners" />

            <p
              :for={msg <- if(@submitted, do: @form[:player_ids].errors, else: [])}
              class="flex items-center gap-2 text-sm text-error"
            >
              <.icon name="hero-exclamation-circle" class="size-5" />
              {translate_error(msg)}
            </p>
          </section>

          <div class="mt-6 flex gap-2">
            <.button variant="link" phx-disable-with="Saving...">Save</.button>
            <.button variant="link" navigate={~p"/schnipo"}>Cancel</.button>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
