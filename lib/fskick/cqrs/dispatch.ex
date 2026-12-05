defmodule Fskick.CQRS.Dispatch do
  @moduledoc """
  Dispatching several already-validated commands as one user action, e.g. a
  form that spans aggregates.
  """

  alias Fskick.App

  @doc """
  Dispatch every command, then wait for each one's projection with
  `await_fun` (which returns `{:ok, struct}` or `{:error, reason}`, like
  `Fskick.CQRS.Projection.await/3`).

  All commands are dispatched before any projection is awaited, so a lagging
  projector never holds back the remaining changes. Stops at the first error.
  The dispatches are not atomic: on an error, commands dispatched before it
  stay applied.

  Returns `:ok` or the first `{:error, reason}`.
  """
  def dispatch_and_await(commands, await_fun) when is_function(await_fun, 1) do
    with :ok <- each_until_error(commands, &App.dispatch/1) do
      each_until_error(commands, await_fun)
    end
  end

  defp each_until_error(commands, fun) do
    Enum.reduce_while(commands, :ok, fn command, :ok ->
      case fun.(command) do
        :ok -> {:cont, :ok}
        {:ok, _struct} -> {:cont, :ok}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end
end
