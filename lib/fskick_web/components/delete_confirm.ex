defmodule FskickWeb.Components.DeleteConfirm do
  @moduledoc """
  A delete button that turns into an inline confirmation ("Delete this game?
  Yes, delete / Cancel"), shared by the edit pages.

  The component only renders. The parent LiveView holds the `confirming`
  state and handles three events: `ask_delete` (show the confirmation),
  `cancel_delete` (hide it) and `delete` (do the deletion, which differs per
  page).
  """

  use FskickWeb, :html

  @button "inline-block rounded-md px-3 py-1 text-error shadow-[0_0_4px_rgb(0_0_0/0.6)]"

  attr :id, :string, required: true, doc: "suffix of the button id: `delete-<id>`"
  attr :noun, :string, required: true, doc: "what is deleted, e.g. \"game\""
  attr :confirming, :boolean, required: true

  def delete_confirm(assigns) do
    assigns = assign(assigns, :button_class, @button)

    ~H"""
    <section id={"delete-#{@id}-section"} class="mt-10 border-t border-gray-500 pt-4">
      <.button
        :if={!@confirming}
        id={"delete-#{@id}"}
        variant="link"
        class={@button_class}
        phx-click="ask_delete"
      >
        <.icon name="hero-trash" class="size-4" /> Delete {@noun}
      </.button>
      <div :if={@confirming} id="confirm-delete" class="flex flex-col gap-3">
        <p class="text-error">Delete this {@noun}? This cannot be undone.</p>
        <div class="flex gap-2">
          <.button
            id="confirm-delete-button"
            variant="link"
            class={[@button_class, "font-semibold"]}
            phx-click="delete"
            phx-disable-with="Deleting..."
          >
            Yes, delete
          </.button>
          <.button id="cancel-delete" variant="link" phx-click="cancel_delete">Cancel</.button>
        </div>
      </div>
    </section>
    """
  end
end
