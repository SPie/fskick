defmodule FskickWeb.Components.PlayerPicker do
  @moduledoc """
  Search-and-add input for choosing players, shared by the game and the
  Schnipo winners forms.

  It shows the chosen players as removable chips and a search box
  (case-insensitive substring via `Fskick.Players.search_players/2`) whose
  suggestions are added by click, or by Enter for the top match. The chosen
  ids are held server-side, never sent as form inputs: whenever they change
  the component sends its parent LiveView

      {FskickWeb.Components.PlayerPicker, id, ids}

  and the parent merges them into its params. The search box has no `name`
  and its typing never reaches an enclosing form's `phx-change`, so the
  picker can sit inside a form without touching it (and Enter does not submit
  it). The hook below does the typing and Enter handling for that reason: a
  form of its own cannot nest inside the parent's form.

  ## Assigns

  - `id` — required; prefixes the DOM ids (`<id>-players`, `<id>-query`,
    `<id>-suggestions`) and identifies the picker in the message above.
  - `exclude` — player ids that cannot be chosen here, e.g. the other team's.
  - `players` — the players the picker starts with (read once, when it is
    first rendered; the parent already knows their ids, so nothing is sent
    for them), for editing an existing selection.
  - `placeholder` — the search box placeholder.
  - `debounce` — milliseconds without typing before a search runs (default
    `400`), so fast typing sends one query, not one per character.

      <.live_component module={PlayerPicker} id="winners" />
  """

  use FskickWeb, :live_component

  alias Fskick.Players

  def update(assigns, socket) do
    {:ok,
     socket
     |> setup(assigns.id, Map.get(assigns, :players, []))
     |> assign(Map.take(assigns, [:id, :exclude, :placeholder, :debounce]))}
  end

  # One-time setup, on the first update: the stream DOM ids need the
  # component id, so the streams cannot be configured in `mount/1`.
  defp setup(%{assigns: %{ids: _}} = socket, _id, _players), do: socket

  defp setup(socket, id, players) do
    socket
    |> assign(
      ids: Enum.map(players, & &1.id),
      suggesting: false,
      exclude: [],
      placeholder: "Add player…",
      debounce: 400
    )
    |> stream_configure(:players, dom_id: &"#{id}-player-#{&1.id}")
    |> stream_configure(:suggestions, dom_id: &"#{id}-suggestion-#{&1.id}")
    |> stream(:players, players)
    |> stream(:suggestions, [])
  end

  def handle_event("search", %{"query" => query}, socket) do
    players = Players.search_players(query, exclude: taken(socket))

    {:noreply,
     socket
     |> stream(:suggestions, players, reset: true)
     |> assign(:suggesting, players != [])}
  end

  # Enter in the search box. Searches again rather than trusting the shown
  # suggestions, which may lag behind the typed text by the debounce.
  def handle_event("add_top", %{"query" => query}, socket) do
    case Players.search_players(query, exclude: taken(socket), limit: 1) do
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
    ids = List.delete(socket.assigns.ids, id)

    {:noreply,
     socket
     |> assign(:ids, ids)
     |> stream_delete_by_dom_id(:players, "#{socket.assigns.id}-player-#{id}")
     |> notify()}
  end

  defp add_player(socket, player) do
    if player.id in taken(socket) do
      socket
    else
      socket
      |> update(:ids, &(&1 ++ [player.id]))
      |> stream_insert(:players, player)
      |> stream(:suggestions, [], reset: true)
      |> assign(:suggesting, false)
      |> push_event("player-picker:added", %{id: socket.assigns.id})
      |> notify()
    end
  end

  defp notify(socket) do
    send(self(), {__MODULE__, socket.assigns.id, socket.assigns.ids})
    socket
  end

  defp taken(socket), do: socket.assigns.ids ++ socket.assigns.exclude

  def render(assigns) do
    ~H"""
    <div id={@id} class="flex flex-col gap-3">
      <ul id={"#{@id}-players"} phx-update="stream" class="flex min-h-8 flex-wrap gap-2">
        <li id={"#{@id}-empty"} class="hidden text-sm opacity-60 only:block">No players yet</li>
        <li
          :for={{dom_id, player} <- @streams.players}
          id={dom_id}
          class="flex items-center gap-1 rounded-full bg-gray-700 py-1 pr-1 pl-3"
        >
          {player.name}
          <button
            type="button"
            phx-click="remove_player"
            phx-target={@myself}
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
          id={"#{@id}-query"}
          type="search"
          placeholder={@placeholder}
          autocomplete="off"
          phx-hook=".PlayerPicker"
          phx-target={@myself}
          data-picker={@id}
          data-debounce={@debounce}
          class="input w-full"
        />
        <ul
          id={"#{@id}-suggestions"}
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
              phx-target={@myself}
              phx-value-id={player.id}
              class="w-full px-3 py-2 text-left hover:bg-gray-700"
            >
              {player.name}
            </button>
          </li>
        </ul>
      </div>

      <script :type={Phoenix.LiveView.ColocatedHook} name=".PlayerPicker">
        export default {
          mounted() {
            let timer

            // Typing searches once it pauses for `data-debounce` milliseconds. Stopping the event keeps
            // an enclosing form's phx-change from validating on every key.
            this.el.addEventListener("input", (event) => {
              event.stopPropagation()
              clearTimeout(timer)
              timer = setTimeout(() => {
                this.pushEventTo(this.el, "search", {query: this.el.value})
              }, Number(this.el.dataset.debounce))
            })

            // Enter adds the top match instead of submitting an enclosing form.
            this.el.addEventListener("keydown", (event) => {
              if (event.key === "Enter") {
                event.preventDefault()
                clearTimeout(timer)
                this.pushEventTo(this.el, "add_top", {query: this.el.value})
              }
            })

            this.handleEvent("player-picker:added", ({id}) => {
              if (this.el.dataset.picker === id) {
                this.el.value = ""
                this.el.focus()
              }
            })
          }
        }
      </script>
    </div>
    """
  end
end
