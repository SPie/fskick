defmodule FskickWeb.SchnipoLive do
  @moduledoc """
  The winners of the yearly Schnipo tournament, newest year first: one card
  per year with its winners. Logged-in users also get an "Add" button.
  """

  use FskickWeb, :live_view

  alias Fskick.Schnipo

  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> stream_configure(:winners, dom_id: &"winners-#{&1.year}")
     |> stream(:winners, Schnipo.list_winners())}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="relative flex w-full items-center justify-center">
        <h2 class="text-center text-md md:text-2xl font-bold">Schnipo</h2>
        <div :if={@current_scope} class="absolute right-0">
          <.button id="new-schnipo" variant="link" navigate={~p"/schnipo/new"}>
            <.icon name="hero-plus" class="size-4" /> Add
          </.button>
        </div>
      </div>

      <div id="winners" phx-update="stream" class="mx-auto mt-6 flex max-w-3xl flex-col gap-4">
        <div
          :for={{dom_id, entry} <- @streams.winners}
          id={dom_id}
          class="rounded-lg border border-gray-500"
        >
          <div class="year relative border-b border-gray-500 py-2 text-center font-bold">
            {entry.year}
            <.link
              :if={@current_scope}
              navigate={~p"/schnipo/#{entry.year}/edit"}
              aria-label="Edit Schnipo winners"
              class="absolute top-1/2 right-3 -translate-y-1/2 font-normal opacity-70 hover:opacity-100"
            >
              <.icon name="hero-pencil-square" class="size-4" />
            </.link>
          </div>
          <ul class="winners p-3 text-center">
            <li :for={player <- entry.players}>
              <.link navigate={~p"/players/#{player.id}"} class="underline">{player.name}</.link>
            </li>
          </ul>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
