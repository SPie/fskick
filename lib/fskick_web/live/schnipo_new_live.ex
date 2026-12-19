defmodule FskickWeb.SchnipoNewLive do
  @moduledoc """
  Records a year's Schnipo winners: a date and the winning players.

  The players are chosen like a game's teams: a search box that belongs to
  its own small form (outside the main form, referenced through the input's
  `form` attribute) so typing and Enter never submit the winners form. The
  chosen players are chips held server-side (ids in `@ids`, chips in a
  stream) and merged into the params on every validation.
  """

  use FskickWeb, :live_view

  alias Fskick.Players
  alias Fskick.Schnipo

  def mount(_params, _session, socket) do
    today = Date.utc_today()
    params = %{"won_on" => Date.to_iso8601(today)}

    {:ok,
     socket
     |> assign(
       today: today,
       params: params,
       ids: [],
       suggesting: false,
       submitted: false,
       form: to_form(Schnipo.change_new_winners(params), as: :schnipo)
     )
     |> stream(:players, [])
     |> stream(:suggestions, [])}
  end

  def handle_event("validate", %{"schnipo" => params}, socket) do
    {:noreply, socket |> assign(:params, params) |> validate()}
  end

  def handle_event("search", %{"query" => query}, socket) do
    players = Players.search_players(query, exclude: socket.assigns.ids)

    {:noreply,
     socket
     |> stream(:suggestions, players, reset: true)
     |> assign(:suggesting, players != [])}
  end

  # Enter in the search box. Searches again rather than trusting the shown
  # suggestions, which may lag behind the typed text by the debounce.
  def handle_event("add_top", %{"query" => query}, socket) do
    case Players.search_players(query, exclude: socket.assigns.ids, limit: 1) do
      [player] -> {:noreply, add_player(socket, player)}
      [] -> {:noreply, socket}
    end
  end

  def handle_event("add_player", %{"id" => id}, socket) do
    case Players.get_player(id) do
      nil -> {:noreply, socket}
      player -> {:noreply, add_player(socket, player)}
    end
  end

  def handle_event("remove_player", %{"id" => id}, socket) do
    {:noreply,
     socket
     |> update(:ids, &List.delete(&1, id))
     |> stream_delete_by_dom_id(:players, "players-#{id}")
     |> validate()}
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

  defp add_player(socket, player) do
    if player.id in socket.assigns.ids do
      socket
    else
      socket
      |> update(:ids, &(&1 ++ [player.id]))
      |> stream_insert(:players, player)
      |> stream(:suggestions, [], reset: true)
      |> assign(:suggesting, false)
      |> push_event("schnipo:player-added", %{})
      |> validate()
    end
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

            <ul id="winners-players" phx-update="stream" class="flex min-h-8 flex-wrap gap-2">
              <li id="winners-empty" class="hidden text-sm opacity-60 only:block">
                No players yet
              </li>
              <li
                :for={{dom_id, player} <- @streams.players}
                id={dom_id}
                class="flex items-center gap-1 rounded-full bg-gray-700 py-1 pr-1 pl-3"
              >
                {player.name}
                <button
                  type="button"
                  phx-click="remove_player"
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
                id="winners-query"
                type="search"
                name="query"
                form="winners-search"
                placeholder="Add player…"
                autocomplete="off"
                phx-debounce="150"
                phx-hook=".WinnerSearch"
                class="input w-full"
              />
              <ul
                id="winners-suggestions"
                phx-update="stream"
                class={[
                  "absolute z-10 mt-1 w-full overflow-hidden rounded-md border border-gray-500 bg-gray-900 shadow-lg",
                  !@suggesting && "hidden"
                ]}
              >
                <li :for={{dom_id, player} <- @streams.suggestions} id={dom_id}>
                  <button
                    type="button"
                    phx-click="add_player"
                    phx-value-id={player.id}
                    class="w-full px-3 py-2 text-left hover:bg-gray-700"
                  >
                    {player.name}
                  </button>
                </li>
              </ul>
            </div>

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

        <%!-- Target of the search input's `form` attribute; must not nest in #schnipo_form. --%>
        <form id="winners-search" phx-change="search" phx-submit="add_top"></form>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".WinnerSearch">
        export default {
          mounted() {
            this.handleEvent("schnipo:player-added", () => {
              this.el.value = ""
              this.el.focus()
            })
          }
        }
      </script>
    </Layouts.app>
    """
  end
end
