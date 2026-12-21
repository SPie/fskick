:persistent_term.put(Fskick.SchnipoFixtures, :atomics.new(1, []))
ExUnit.start()
Ecto.Adapters.SQL.Sandbox.mode(Fskick.Repo, :manual)
Ecto.Adapters.SQL.Sandbox.mode(Fskick.KeyRepo, :manual)
