defmodule FskickWeb.PlayerEditLive do
  use FskickWeb, :live_view

  alias Fskick.Players

  def mount(%{"id" => id}, _session, socket) do
    case Players.get_player_with_user(id) do
      nil -> {:ok, player_not_found(socket)}
      player -> {:ok, assign_player(socket, player)}
    end
  end

  def handle_event("validate", %{"player" => params}, socket) do
    form =
      socket.assigns.current_scope
      |> Players.validate_player_form(socket.assigns.player, params)
      |> to_form(as: :player)

    {:noreply, assign(socket, form: form)}
  end

  def handle_event("save", %{"player" => params}, socket) do
    %{current_scope: scope, player: player} = socket.assigns

    socket =
      scope
      |> Players.update_player(player.id, params)
      |> after_save(socket)

    {:noreply, socket}
  end

  defp after_save({:ok, player}, socket) do
    socket
    |> put_flash(:info, "Player updated.")
    |> push_navigate(to: ~p"/players/#{player.id}")
  end

  defp after_save({:error, %Ecto.Changeset{} = changeset}, socket) do
    assign(socket, form: to_form(changeset, as: :player))
  end

  # The events are stored; only the read model has not caught up yet.
  defp after_save({:error, :projection_timeout}, socket) do
    socket
    |> put_flash(:info, "Player updated, it may take a moment to appear.")
    |> push_navigate(to: ~p"/players/#{socket.assigns.player.id}")
  end

  # Includes :not_found, which may be the player's user erased meanwhile after
  # the name was already saved, so reload rather than assume.
  defp after_save({:error, _reason}, socket) do
    case Players.get_player_with_user(socket.assigns.player.id) do
      nil ->
        player_not_found(socket)

      player ->
        socket
        |> put_flash(
          :error,
          "Some of the changes may not have been saved. The form shows the saved " <>
            "values; please check them and save again."
        )
        |> assign_player(player)
    end
  end

  defp assign_player(socket, player) do
    assign(socket, player: player, form: to_form(Players.change_player(player), as: :player))
  end

  defp player_not_found(socket) do
    socket
    |> put_flash(:error, "Player not found")
    |> push_navigate(to: ~p"/players")
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-md">
        <h1 class="text-2xl font-bold mb-6">Edit player</h1>

        <.form for={@form} id="player_form" phx-change="validate" phx-submit="save">
          <.input field={@form[:name]} type="text" label="Name" phx-debounce="300" />
          <.input
            :if={@player.user}
            field={@form[:email]}
            type="email"
            label="Email"
            phx-debounce="300"
          />

          <div class="flex gap-2 mt-4">
            <.button variant="link" phx-disable-with="Saving...">Save</.button>
            <.button variant="link" navigate={~p"/players/#{@player.id}"}>Cancel</.button>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
