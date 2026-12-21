defmodule FskickWeb.GameEditLive do
  @moduledoc """
  Edits a recorded game: its date, both teams and the outcome. The season is
  shown but cannot be changed.

  Works like `FskickWeb.GameNewLive` (the shared form parts are in
  `FskickWeb.Components.GameFields`): each team is a
  `FskickWeb.Components.PlayerPicker` that starts with the game's current
  players, whose ids are kept in `@ids` and merged into the form params on
  every validation. Saving dispatches one `ChangeGame` command through
  `Fskick.Games.update_game/4`, so the outcome, date and roster change
  together. The page also deletes the game, after an inline confirmation
  (`Fskick.Games.delete_game/2`).
  """

  use FskickWeb, :live_view

  import FskickWeb.Components.GameFields

  alias Fskick.Games
  alias Fskick.Seasons
  alias FskickWeb.Components.PlayerPicker

  @teams %{"team_a" => :team_a, "team_b" => :team_b}

  def mount(%{"id" => id}, _session, socket) do
    case Games.get_game_for_edit(id) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "Game not found.")
         |> push_navigate(to: ~p"/games")}

      game ->
        players = %{
          team_a: Games.team_players(game, :team_a),
          team_b: Games.team_players(game, :team_b)
        }

        {:ok,
         assign(socket,
           game: game,
           season: Seasons.get_season(game.season_id),
           today: Date.utc_today(),
           players: players,
           params: %{
             "played_at" => game.played_at |> DateTime.to_date() |> Date.to_iso8601(),
             "outcome" => game.outcome
           },
           ids: Map.new(players, fn {team, list} -> {team, Enum.map(list, & &1.id)} end),
           submitted: false,
           confirm_delete: false,
           form: to_form(Games.change_game(game), as: :game)
         )}
    end
  end

  def handle_event("validate", %{"game" => params}, socket) do
    {:noreply, socket |> assign(:params, params) |> validate()}
  end

  def handle_event("save", %{"game" => params}, socket) do
    socket = assign(socket, params: params, submitted: true)
    %{game: game, current_scope: scope} = socket.assigns

    case Games.update_game(scope, game, attrs(socket)) do
      {:ok, :unchanged} ->
        {:noreply, push_navigate(socket, to: back_path(game))}

      {:ok, _command} ->
        {:noreply,
         socket
         |> put_flash(:info, "Game updated.")
         |> push_navigate(to: back_path(game))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, form: to_form(changeset, as: :game))}

      # The events are stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Game updated, it may take a moment to show.")
         |> push_navigate(to: back_path(game))}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "The game could not be updated. Please try again.")}
    end
  end

  def handle_event("ask_delete", _params, socket) do
    {:noreply, assign(socket, :confirm_delete, true)}
  end

  def handle_event("cancel_delete", _params, socket) do
    {:noreply, assign(socket, :confirm_delete, false)}
  end

  def handle_event("delete", _params, socket) do
    %{game: game, current_scope: scope} = socket.assigns

    case Games.delete_game(scope, game) do
      {:ok, :deleted} ->
        {:noreply,
         socket |> put_flash(:info, "Game deleted.") |> push_navigate(to: back_path(game))}

      # Deleted by someone else in the meantime.
      {:error, :not_found} ->
        {:noreply,
         socket |> put_flash(:error, "Game not found.") |> push_navigate(to: back_path(game))}

      # The events are stored; only the read model has not caught up yet.
      {:error, :projection_timeout} ->
        {:noreply,
         socket
         |> put_flash(:info, "Game deleted, it may take a moment to show.")
         |> push_navigate(to: back_path(game))}

      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:confirm_delete, false)
         |> put_flash(:error, "The game could not be deleted. Please try again.")}
    end
  end

  # A team's picker reports its chosen players.
  def handle_info({PlayerPicker, id, ids}, socket) do
    team = Map.fetch!(@teams, id)
    {:noreply, socket |> update(:ids, &Map.put(&1, team, ids)) |> validate()}
  end

  defp validate(socket) do
    form =
      socket.assigns.game
      |> Games.validate_game_change(attrs(socket))
      |> to_form(as: :game)

    assign(socket, :form, form)
  end

  defp attrs(socket) do
    %{ids: ids, params: params} = socket.assigns
    Map.merge(params, %{"team_a" => ids.team_a, "team_b" => ids.team_b})
  end

  defp back_path(game), do: ~p"/games?#{[season: game.season_id]}"

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-4xl">
        <h1 class="mb-6 text-2xl font-bold">Edit game</h1>

        <.form for={@form} id="game_form" phx-change="validate" phx-submit="save">
          <div class="grid gap-x-4 sm:grid-cols-2">
            <div class="fieldset mb-2">
              <span class="label mb-1">Season</span>
              <p id="game-season" class="py-2">{@season && @season.name}</p>
            </div>
            <.input
              field={@form[:played_at]}
              type="date"
              label="Date"
              max={Date.to_iso8601(@today)}
            />
          </div>

          <.teams_and_outcome form={@form} ids={@ids} players={@players} submitted={@submitted} />

          <div class="mt-6 flex gap-2">
            <.button variant="link" phx-disable-with="Saving...">Save</.button>
            <.button variant="link" navigate={back_path(@game)}>Cancel</.button>
          </div>
        </.form>

        <section id="delete-game-section" class="mt-10 border-t border-gray-500 pt-4">
          <.button
            :if={!@confirm_delete}
            id="delete-game"
            variant="link"
            class="inline-block rounded-md px-3 py-1 text-error shadow-[0_0_4px_rgb(0_0_0/0.6)]"
            phx-click="ask_delete"
          >
            <.icon name="hero-trash" class="size-4" /> Delete game
          </.button>
          <div :if={@confirm_delete} id="confirm-delete" class="flex flex-col gap-3">
            <p class="text-error">Delete this game? This cannot be undone.</p>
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
end
