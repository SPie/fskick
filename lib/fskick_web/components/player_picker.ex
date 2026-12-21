defmodule FskickWeb.Components.PlayerPicker do
  @moduledoc """
  Search-and-add input for choosing players, shared by the game and the
  Schnipo winners forms.

  It shows the chosen players as removable chips and a search box
  (case-insensitive substring via `Fskick.Players.search_players/2`) whose
  suggestions are added by click, or by keyboard: arrow keys and Tab move a
  highlight through them and Enter adds the highlighted one (or the top match
  when none is). The chosen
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
      error: nil,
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
     |> assign(suggesting: players != [], error: nil)}
  end

  # Escape or a click outside the suggestions.
  def handle_event("close", _params, socket) do
    {:noreply, assign(socket, :suggesting, false)}
  end

  # Enter while the suggestions are closed: the typed text must be the full
  # name of a player that can still be chosen, otherwise it is refused.
  def handle_event("add_exact", %{"query" => query}, socket) do
    name = query |> String.trim() |> String.downcase()

    match =
      query
      |> Players.search_players(exclude: taken(socket), limit: 100)
      |> Enum.find(&(String.downcase(&1.name) == name))

    case match do
      nil when name == "" ->
        {:noreply, socket}

      nil ->
        {:noreply, assign(socket, :error, "No available player named “#{String.trim(query)}”")}

      player ->
        {:noreply, add_player(socket, player)}
    end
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
      |> assign(suggesting: false, error: nil)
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
        <p :if={@error} id={"#{@id}-error"} class="mt-1 text-sm text-error">{@error}</p>
        <ul
          id={"#{@id}-suggestions"}
          phx-update="stream"
          role="listbox"
          class={[
            "absolute z-10 mt-1 w-full overflow-hidden rounded-md border border-gray-500 bg-gray-900 shadow-lg",
            !@suggesting && "hidden"
          ]}
        >
          <li :for={{dom_id, player} <- @streams.suggestions} id={dom_id}>
            <button
              type="button"
              role="option"
              tabindex="-1"
              phx-click="add_player"
              phx-target={@myself}
              phx-value-id={player.id}
              class="w-full px-3 py-2 text-left hover:bg-gray-700 data-[active]:bg-blue-600 data-[active]:font-semibold data-[active]:text-white data-[active]:shadow-[inset_4px_0_0_0_var(--color-blue-300)]"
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
            let active = -1

            const list = () => document.getElementById(`${this.el.dataset.picker}-suggestions`)
            const items = () => Array.from(list().querySelectorAll("button"))
            const visible = () => !list().classList.contains("hidden") && items().length > 0

            // Highlights one suggestion (or none for -1).
            const highlight = (index) => {
              active = index
              items().forEach((item, i) => {
                if (i === index) {
                  item.setAttribute("data-active", "")
                  item.setAttribute("aria-selected", "true")
                  item.scrollIntoView({block: "nearest"})
                } else {
                  item.removeAttribute("data-active")
                  item.setAttribute("aria-selected", "false")
                }
              })
            }

            const close = () => {
              highlight(-1)
              this.pushEventTo(this.el, "close", {})
            }

            // A click outside the picker closes the suggestions.
            this.outside = (event) => {
              if (visible() && !this.el.parentElement.parentElement.contains(event.target)) close()
            }
            document.addEventListener("mousedown", this.outside)

            // Escape closes the suggestions wherever the focus is (listened for on the document,
            // in the capture phase, so nothing else can swallow it first).
            this.escape = (event) => {
              if (event.key === "Escape" && visible()) {
                event.preventDefault()
                event.stopPropagation()
                clearTimeout(timer)
                close()
              }
            }
            document.addEventListener("keydown", this.escape, true)

            // New results never keep a stale highlight.
            this.observer = new MutationObserver(() => { active = -1 })
            this.observer.observe(list(), {childList: true})

            // Typing searches once it pauses for `data-debounce` milliseconds. Stopping the event keeps
            // an enclosing form's phx-change from validating on every key.
            this.el.addEventListener("input", (event) => {
              event.stopPropagation()
              clearTimeout(timer)
              timer = setTimeout(() => {
                this.pushEventTo(this.el, "search", {query: this.el.value})
              }, Number(this.el.dataset.debounce))
            })

            // Arrow keys and Tab move through the suggestions; Enter adds the highlighted one, or the
            // top match when none is highlighted, instead of submitting an enclosing form.
            this.el.addEventListener("keydown", (event) => {
              const count = visible() ? items().length : 0
              const down = event.key === "ArrowDown" || (event.key === "Tab" && !event.shiftKey)
              const up = event.key === "ArrowUp" || (event.key === "Tab" && event.shiftKey)

              if (count > 0 && (down || up)) {
                const next = down ? active + 1 : active - 1
                const isTab = event.key === "Tab"

                // Tab past either end leaves the field as usual.
                if (isTab && (next >= count || next < 0)) return

                event.preventDefault()
                highlight(Math.max(0, Math.min(count - 1, next)))
              } else if (event.key === "Enter") {
                event.preventDefault()
                clearTimeout(timer)
                if (count > 0 && active >= 0) {
                  items()[active].click()
                } else if (count > 0) {
                  this.pushEventTo(this.el, "add_top", {query: this.el.value})
                } else {
                  this.pushEventTo(this.el, "add_exact", {query: this.el.value})
                }
              }
            })

            this.handleEvent("player-picker:added", ({id}) => {
              if (this.el.dataset.picker === id) {
                this.el.value = ""
                this.el.focus()
              }
            })
          },
          destroyed() {
            document.removeEventListener("mousedown", this.outside)
            document.removeEventListener("keydown", this.escape, true)
            if (this.observer) this.observer.disconnect()
          }
        }
      </script>
    </div>
    """
  end
end
