defmodule FskickWeb.Components.GameFields do
  @moduledoc """
  The part of the game forms (new and edit) that is the same in both: the two
  team panels with their `FskickWeb.Components.PlayerPicker`s, the draw toggle
  between them and the outcome error.

  The outcome is three radio inputs styled as toggle buttons ("🏆 Team A won",
  "Draw 🤝", "🏆 Team B won"); the panels preview how the game will look on
  `/games`. The player ids are held by the parent LiveView (reported by the
  pickers) and passed in as `ids`.
  """

  use FskickWeb, :html

  alias FskickWeb.Components.PlayerPicker

  attr :form, Phoenix.HTML.Form, required: true
  attr :ids, :map, required: true, doc: "chosen player ids, as %{team_a: [...], team_b: [...]}"
  attr :submitted, :boolean, required: true, doc: "team and outcome errors show after a submit"

  attr :players, :map,
    default: %{team_a: [], team_b: []},
    doc: "players each picker starts with, as %{team_a: [...], team_b: [...]}"

  def teams_and_outcome(assigns) do
    assigns = assign(assigns, :outcome, to_string(assigns.form[:outcome].value))

    ~H"""
    <div class="mt-4 grid gap-4 sm:grid-cols-[1fr_auto_1fr]">
      <.team_panel
        team={:team_a}
        label="Team A"
        exclude={@ids.team_b}
        players={@players.team_a}
        result={result(@outcome, :team_a)}
        errors={if @submitted, do: @form[:team_a].errors, else: []}
      />

      <div class="flex items-center justify-center">
        <label
          id="outcome-draw"
          class={[
            "flex cursor-pointer flex-col items-center gap-1 rounded-full border-2 px-6 py-4 transition",
            "has-[input:focus-visible]:outline-2 has-[input:focus-visible]:outline-offset-2",
            if(@outcome == "draw",
              do: "selected border-sky-500 bg-sky-900/40",
              else: "border-gray-500 hover:border-gray-300"
            )
          ]}
        >
          <input
            type="radio"
            name="game[outcome]"
            value="draw"
            checked={@outcome == "draw"}
            class="sr-only"
          />
          <span class="text-2xl" aria-hidden="true">🤝</span>
          <span class="font-semibold">Draw</span>
        </label>
      </div>

      <.team_panel
        team={:team_b}
        label="Team B"
        exclude={@ids.team_a}
        players={@players.team_b}
        result={result(@outcome, :team_b)}
        errors={if @submitted, do: @form[:team_b].errors, else: []}
      />
    </div>

    <p
      :for={msg <- if(@submitted, do: @form[:outcome].errors, else: [])}
      id="outcome-error"
      class="mt-3 flex items-center justify-center gap-2 text-sm text-error"
    >
      <.icon name="hero-exclamation-circle" class="size-5" />
      {if msg == {"can't be blank", [validation: :required]},
        do: "Choose the winner or a draw",
        else: translate_error(msg)}
    </p>
    """
  end

  attr :team, :atom, required: true
  attr :label, :string, required: true
  attr :exclude, :list, required: true, doc: "player ids that cannot join this team"
  attr :players, :list, required: true, doc: "players the picker starts with"
  attr :result, :atom, values: [:won, :lost, :draw, nil], required: true
  attr :errors, :list, required: true

  defp team_panel(assigns) do
    ~H"""
    <section
      id={"#{@team}-panel"}
      class={[
        "flex flex-col gap-3 rounded-lg border-2 p-4 transition",
        @result == :won && "winner border-green-600 bg-green-900/40",
        @result == :lost && "loser border-gray-500 opacity-60 hover:opacity-100",
        @result == :draw && "border-sky-500 bg-sky-900/20",
        @result == nil && "border-gray-500"
      ]}
    >
      <h2 class="text-lg font-semibold">
        <span :if={@result == :won} aria-hidden="true">🏆</span> {@label}
      </h2>

      <.live_component
        module={PlayerPicker}
        id={to_string(@team)}
        exclude={@exclude}
        players={@players}
      />

      <p :for={msg <- @errors} class="flex items-center gap-2 text-sm text-error">
        <.icon name="hero-exclamation-circle" class="size-5" />
        {translate_error(msg)}
      </p>

      <label
        id={"outcome-#{@team}"}
        class={[
          "mt-auto flex cursor-pointer items-center justify-center gap-2 rounded-md border-2 px-4 py-2 font-semibold transition",
          "has-[input:focus-visible]:outline-2 has-[input:focus-visible]:outline-offset-2",
          if(@result == :won,
            do: "selected border-green-500 bg-green-700/60",
            else: "border-gray-500 hover:border-green-500"
          )
        ]}
      >
        <input
          type="radio"
          name="game[outcome]"
          value={"#{@team}_won"}
          checked={@result == :won}
          class="sr-only"
        />
        <span aria-hidden="true">🏆</span> {@label} won
      </label>
    </section>
    """
  end

  defp result("draw", _team), do: :draw
  defp result("team_a_won", :team_a), do: :won
  defp result("team_b_won", :team_b), do: :won
  defp result("", _team), do: nil
  defp result(_outcome, _team), do: :lost
end
