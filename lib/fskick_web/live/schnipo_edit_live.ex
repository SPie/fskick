defmodule FskickWeb.SchnipoEditLive do
  @moduledoc """
  Edits a year's Schnipo entry: the date it was won on and its winners. The
  year is shown but cannot be changed, so the date must stay in it.

  Works like `FskickWeb.SchnipoNewLive`: the winners are a
  `FskickWeb.Components.PlayerPicker` that starts with the entry's current
  players, whose ids are kept in `@ids` and merged into the form params on
  every validation. Saving dispatches one `ChangeSchnipoEntry` command through
  `Fskick.Schnipo.update_winners/4`. The page also deletes the entry, after an
  inline confirmation (`Fskick.Schnipo.delete_entry/2`).
  """

  use FskickWeb, :live_view

  alias Fskick.Schnipo
  alias FskickWeb.Components.PlayerPicker

  def mount(%{"year" => year}, _session, socket) do
    case Schnipo.get_winners_for_edit(year) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Schnipo entry not found.")
         |> push_navigate(to: ~p"/schnipo")}

      entry ->
        {:ok,
         assign(socket,
           entry: entry,
           today: Date.utc_today(),
           params: %{"won_on" => Date.to_iso8601(entry.won_on)},
           ids: Enum.map(entry.players, & &1.id),
           submitted: false,
           confirm_delete: false,
           form: to_form(Schnipo.change_winners(entry), as: :schnipo)
         )}
    end
  end

  def handle_event("validate", %{"schnipo" => params}, socket) do
    {:noreply, socket |> assign(:params, params) |> validate()}
  end

  def handle_event("save", %{"schnipo" => params}, socket) do
    socket = assign(socket, params: params, submitted: true)
    %{entry: entry, current_scope: scope} = socket.assigns

    case Schnipo.update_winners(scope, entry, attrs(socket)) do
      {:ok, :unchanged} ->
        {:noreply, push_navigate(socket, to: ~p"/schnipo")}

      {:ok, _command} ->
        {:noreply,
         socket
         |> put_flash(:info, "Schnipo winners updated.")
         |> push_navigate(to: ~p"/schnipo")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: :schnipo))}

      # The events are stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Winners updated, it may take a moment to show.")
         |> push_navigate(to: ~p"/schnipo")}

      {:error, _reason} ->
        {:noreply,
         put_flash(socket, :error, "The winners could not be updated. Please try again.")}
    end
  end

  def handle_event("ask_delete", _params, socket) do
    {:noreply, assign(socket, :confirm_delete, true)}
  end

  def handle_event("cancel_delete", _params, socket) do
    {:noreply, assign(socket, :confirm_delete, false)}
  end

  def handle_event("delete", _params, socket) do
    %{entry: entry, current_scope: scope} = socket.assigns

    case Schnipo.delete_entry(scope, entry) do
      {:ok, :deleted} ->
        {:noreply,
         socket
         |> put_flash(:info, "Schnipo entry deleted.")
         |> push_navigate(to: ~p"/schnipo")}

      # Deleted by someone else in the meantime.
      {:error, :not_found} ->
        {:noreply,
         socket
         |> put_flash(:error, "Schnipo entry not found.")
         |> push_navigate(to: ~p"/schnipo")}

      # The events are stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Schnipo entry deleted, it may take a moment to show.")
         |> push_navigate(to: ~p"/schnipo")}

      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:confirm_delete, false)
         |> put_flash(:error, "The entry could not be deleted. Please try again.")}
    end
  end

  # The picker reports the chosen players.
  def handle_info({PlayerPicker, "winners", ids}, socket) do
    {:noreply, socket |> assign(:ids, ids) |> validate()}
  end

  defp validate(socket) do
    form =
      socket.assigns.entry
      |> Schnipo.validate_winners_change(attrs(socket))
      |> to_form(as: :schnipo)

    assign(socket, :form, form)
  end

  defp attrs(socket), do: Map.put(socket.assigns.params, "player_ids", socket.assigns.ids)

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-xl">
        <h1 class="mb-6 text-2xl font-bold">Edit Schnipo winners</h1>

        <.form for={@form} id="schnipo_form" phx-change="validate" phx-submit="save">
          <div class="grid gap-x-4 sm:grid-cols-2">
            <div class="fieldset mb-2">
              <span class="label mb-1">Year</span>
              <p id="schnipo-year" class="py-2">{@entry.year}</p>
            </div>
            <.input
              field={@form[:won_on]}
              type="date"
              label="Date"
              min={Date.to_iso8601(Date.new!(@entry.year, 1, 1))}
              max={Date.to_iso8601(min_date(@today, Date.new!(@entry.year, 12, 31)))}
            />
          </div>

          <section
            id="winners-panel"
            class="mt-4 flex flex-col gap-3 rounded-lg border-2 border-gray-500 p-4"
          >
            <h2 class="text-lg font-semibold">Winners</h2>

            <.live_component module={PlayerPicker} id="winners" players={@entry.players} />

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

        <section id="delete-schnipo-section" class="mt-10 border-t border-gray-500 pt-4">
          <.button
            :if={!@confirm_delete}
            id="delete-schnipo"
            variant="link"
            class="inline-block rounded-md px-3 py-1 text-error shadow-[0_0_4px_rgb(0_0_0/0.6)]"
            phx-click="ask_delete"
          >
            <.icon name="hero-trash" class="size-4" /> Delete Schnipo entry
          </.button>
          <div :if={@confirm_delete} id="confirm-delete" class="flex flex-col gap-3">
            <p class="text-error">Delete this Schnipo entry? This cannot be undone.</p>
            <div class="flex gap-2">
              <.button
                id="confirm-delete-button"
                variant="link"
                class="inline-block rounded-md px-3 py-1 font-semibold text-error shadow-[0_0_4px_rgb(0_0_0/0.6)]"
                phx-click="delete"
                phx-disable-with="Deleting..."
              >
                Yes, delete
              </.button>
              <.button id="cancel-delete" variant="link" phx-click="cancel_delete">Cancel</.button>
            </div>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp min_date(left, right), do: Enum.min([left, right], Date)
end
