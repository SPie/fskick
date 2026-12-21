defmodule Fskick.SchnipoFixtures do
  @moduledoc """
  Test helpers for Schnipo winners.
  """

  alias Fskick.Schnipo
  alias Fskick.Users.Scope
  alias Fskick.UsersFixtures

  @doc """
  A year no earlier test used. The in-memory event store outlives a test's
  sandbox, and a year can only be recorded once, so tests cannot share years.
  """
  def unique_year() do
    # A counter of its own (created in `test_helper.exs`): the VM's unique
    # integers also advance for every generated name, so they wrap around the
    # year range too quickly and hand out the same year twice.
    counter = :persistent_term.get(__MODULE__)
    # Steps of four leave the following years free for tests that need a
    # neighbouring year ("newer than").
    1000 + 4 * rem(:atomics.add_get(counter, 1, 1), 2000)
  end

  @doc "Record winners for `year` (in January) through the context."
  def schnipo_fixture(year, player_ids) do
    scope = Scope.for_user(UsersFixtures.user_fixture())

    {:ok, entry} =
      Schnipo.record_winners(scope, %{
        "won_on" => Date.to_iso8601(Date.new!(year, 1, 1)),
        "player_ids" => player_ids
      })

    entry
  end
end
