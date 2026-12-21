# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Initial setup
mix setup

# Start dev server
mix phx.server
# or with IEx
iex -S mix phx.server

# Run all tests
mix test

# Run a single test file
mix test test/fskick_web/controllers/page_controller_test.exs

# Run previously failed tests
mix test --failed

# Pre-commit check (compile with warnings-as-errors, remove unused deps, format, test)
mix precommit

# Database
mix ecto.setup       # create + migrate + seed
mix ecto.reset       # drop + setup
mix ecto.gen.migration migration_name_using_underscores

# Event store
mix event_store.setup   # create + init
mix event_store.reset   # drop + setup

# Write-side mix tasks (CQRS commands)
mix fskick.players.new "Alice"
mix fskick.seasons.new "2026"
mix fskick.seasons.activate "2026"

# Read-side mix tasks
mix fskick.seasons.list

# Asset build (dev)
mix assets.build
```

The `precommit` alias runs in `:test` env. Run it before finishing any change set.

## Architecture

This is a Phoenix 1.8 + LiveView application backed by PostgreSQL via Ecto.

**Key namespaces:**
- `Fskick` — business logic / context modules (lives under `lib/fskick/`)
- `FskickWeb` — web layer: router, controllers, LiveViews, components (lives under `lib/fskick_web/`)

**Web layer wiring (`lib/fskick_web.ex`):**
- `use FskickWeb, :live_view` — sets up LiveView with html_helpers (imports `FskickWeb.CoreComponents`, aliases `FskickWeb.Layouts` and `Phoenix.LiveView.JS`)
- `use FskickWeb, :html` — for function component modules
- `use FskickWeb, :controller` — for controllers
- All templates have `FskickWeb.CoreComponents` and `FskickWeb.Layouts` available without explicit aliasing

**CQRS/Event Sourcing:** Commanded (`~> 1.4`) with `commanded_eventstore_adapter` and `eventstore`. The Commanded application is `Fskick.App` (`lib/fskick/app.ex`, `use Commanded.Application`). The event store is `Fskick.EventStore` (`lib/fskick/event_store.ex`, `use EventStore`). Both are started as supervised children in `Fskick.Application`. Config lives under `config :fskick, Fskick.App` (event store adapter) and `config :fskick, event_stores: [Fskick.EventStore]`.

**Databases:** two in dev — `fskick_dev` (read model, `Fskick.Repo`) and `fskick_eventstore_dev` (events, `Fskick.EventStore`). The read model is disposable: it is dropped and replayed from events as a matter of routine. A **third repo**, `Fskick.KeyRepo` (`lib/fskick/key_repo.ex`), points at the *event store* database and owns only `user_crypto_keys` — the per-user PII keys, which cannot be rebuilt from anything. It is deliberately **absent from `:ecto_repos`** so `mix ecto.drop`/`mix ecto.reset` can never reach the event store; `mix ecto.create`/`ecto.migrate` name it explicitly with `-r Fskick.KeyRepo`, and `Fskick.Release.migrate/0` migrates it as a separate step. Its migrations live in `priv/key_repo/migrations` and it uses `migration_source: "keys_schema_migrations"` to avoid colliding with EventStore's own `schema_migrations` table. Never query `Fskick.Users.CryptoKey` through `Fskick.Repo`.

**Rebuilding the read model:** `mix ecto.reset` alone does *not* refill it. Each projector's position lives both in `projection_versions` (read-model DB, dropped by the reset) and in a persistent subscription in the event store DB, which survives — so on the next boot the projector resumes at the tail and the emptied tables stay empty. Force a replay by deleting the projector subscriptions with `Fskick.EventStore.delete_all_streams_subscription/1` while the app is stopped (Commanded's `start_from: :origin` applies only to freshly created subscriptions). Never delete the subscription of `Fskick.Seasons.ProcessManagers.SoleActiveSeason` — replaying a process manager re-dispatches its commands.

**Context layout for CQRS entities** (established by `Fskick.Players`):

- `lib/fskick/<context>.ex` — public API. Write side dispatches commands via `Fskick.App.dispatch/1`; read side queries the projection through `Fskick.Repo`.
- `lib/fskick/<context>/commands/<verb>_<entity>.ex` — command as an embedded Ecto schema with `new/1` returning `{:ok, command} | {:error, changeset}`. Structural validation lives here: presence, trimming/formatting, and cross-aggregate uniqueness checks against the read model.
- `lib/fskick/<context>/aggregates/<entity>.ex` — aggregate root with `execute/2` + `apply/2`. Enforces state-dependent invariants only (e.g. `{:error, :already_created}`); returns events on success.
- `lib/fskick/<context>/events/<past_tense>.ex` — plain struct with `@derive Jason.Encoder`.
- `lib/fskick/<context>/projectors/<entity>.ex` — `use Commanded.Projections.Ecto` with an explicit `name:` string; writes the read-model row via `Ecto.Multi`. All writes must stay inside the `Multi` returned to `project/3` so they commit atomically with Commanded's `projection_versions` advance — never reach out to `Repo.update_all/3` directly.
- `lib/fskick/<context>/process_managers/<name>.ex` — `use Commanded.ProcessManagers.ProcessManager` with an explicit `name:` string. Enforces **cross-aggregate invariants** by reacting to events and dispatching commands. Its `defstruct` state **must** carry `@derive Jason.Encoder` because Commanded snapshots PM state to the event store as JSON. Supervise the PM in `Fskick.Application` alongside the projectors.
- `lib/fskick/<context>/<entity>.ex` — read-model `Ecto.Schema` with `@primary_key {:id, :binary_id, autogenerate: false}`. Written only by the projector; never used for casting user input.

The context generates the aggregate id (`Ecto.UUID.generate/0`) before dispatching, then waits for the projection via `Fskick.CQRS.Projection.await/3` (`lib/fskick/cqrs/projection.ex`), which polls `Repo.get/2` until the row appears or returns `{:error, :projection_timeout}`. Callers receive a consistent `{:ok, struct}`. Pass `match: predicate_fn` to wait for a row that *already exists* to satisfy a condition (e.g. `match: & &1.active` when waiting for an update to land). Use this shared helper instead of re-implementing the polling loop in each context. When one user action dispatches several commands (forms spanning aggregates), use `Fskick.CQRS.Dispatch.dispatch_and_await/2` (`lib/fskick/cqrs/dispatch.ex`): it dispatches all commands, then awaits each projection, stopping at the first error.

Aggregates are routed in `Fskick.Router` with `identify/2` (prefix per aggregate, e.g. `prefix: "player-"`, `prefix: "season-"`) and `dispatch/2`.

Mix tasks for write-side operations live at `lib/mix/tasks/fskick.<context>.<verb>.ex` (e.g. `mix fskick.players.new "Alice"`, `mix fskick.seasons.new "2026"`, `mix fskick.seasons.activate "2026"`) and call into the context, not the command/aggregate directly.

**Player concept:** a Player is the canonical participant entity in fskick. Identity is a server-generated `binary_id` (UUID); the only intrinsic attribute today is a `name`, which must be unique across all players. Players are created exactly once — the aggregate rejects re-creation with `{:error, :already_created}` — and can be renamed — by their own user (`RenamePlayer` → `PlayerRenamed`, see profile editing below) or by any logged-in user (`ChangePlayer` → `PlayerChanged`, see player editing below); there is no delete operation yet. The read-model row in `players` is the lookup surface for the rest of the app (e.g. uniqueness checks during command validation); the aggregate stream `player-<uuid>` is the source of truth.

**Season concept:** a Season groups gameplay over a period of time. Identity is a server-generated `binary_id` (UUID); intrinsic attributes today are a `name` (unique across all seasons) and an `active` boolean that defaults to `false`. As with players, seasons are created exactly once and the aggregate rejects re-creation with `{:error, :already_created}`. The read-model row in `seasons` is the lookup surface; the aggregate stream `season-<uuid>` is the source of truth.

**Season activation:** `mix fskick.seasons.activate "2026"` calls `Fskick.Seasons.activate_season/1`, which resolves the name to a UUID via the read model and dispatches `ActivateSeason`. The aggregate enforces state-dependent invariants — `{:error, :not_found}` when the season has never been created, `{:error, :already_active}` when it is already active — and emits a `SeasonActivated` event on success; the symmetric `DeactivateSeason` command yields `{:error, :already_inactive}` / `SeasonDeactivated`. Activating an already-active season is a **silent no-op success** at the context layer (it short-circuits before dispatching). The cross-aggregate invariant **"at most one active season"** is enforced by `Fskick.Seasons.ProcessManagers.SoleActiveSeason` (`lib/fskick/seasons/process_managers/sole_active_season.ex`), a singleton process manager (identity `"sole-active-season"`) that listens for `SeasonActivated` and, when a different season was previously active, dispatches `DeactivateSeason` for it. Zero active seasons is allowed. The context waits for both projection updates (target → active, previous → inactive) before returning, using `Projection.await/3`'s `:match` predicate.

The PM uses `interested?(%SeasonActivated{}) → {:start, "sole-active-season"}` (idempotent start, **not** `:start!` — that variant raises if the instance already exists and breaks on replay) and `interested?(%SeasonDeactivated{}) → {:continue, "sole-active-season"}`. Its `defstruct` carries `@derive Jason.Encoder` so Commanded can snapshot it.

**Season management UI:** there is deliberately **no seasons list page and no separate "Manage" tab** — the dropdown on the Seasons page (`/`, `FskickWeb.HomeLive`) is the list. It marks the active season with a " ●" suffix on its option (plain text, since a native `<select>` cannot style part of an option); the page carries no further active marker. Logged-in users also see "Edit" (for the selected season) and "New season" there. `HomeLive` preselects a season from the optional `?season=<id>` query parameter (unknown ids fall back to the active season), which both forms use on return.

**Season creation UI:** `/seasons/new` (`FskickWeb.SeasonNewLive`, in the `:manage` live_session) calls `Fskick.Seasons.create_season/2`. The form has the name and an "Activate this season" checkbox, unchecked by default, and validates live through `Seasons.change_new_season/1` (`CreateSeason.changeset/1`). With `activate: true` the single `CreateSeason` command makes the aggregate emit `SeasonCreated` (still `active: false`) **and** `SeasonActivated` in one append, so a season can never end up created but not activated; the activation stays its own event because `SoleActiveSeason` reacts to it. The context reads the previously active season before dispatching and awaits its deactivation as `activate_season/1` does. On success the LiveView navigates to `/?season=<id>`. Name uniqueness is checked against the read model only, so two simultaneous creates of the same name can both succeed (accepted, same as players).

**Season editing:** `/seasons/:id/edit` (`FskickWeb.SeasonEditLive`, in the `:manage` live_session) renames a season and, when it is not active, offers the same "Activate this season" checkbox as the creation form; an active season shows a note instead, since there is no deactivation in the UI. It calls `Fskick.Seasons.update_season/2`, which dispatches one `ChangeSeason` command (`ChangeSeason.new/2` takes the read-model season, so `season_id` is never cast from input and the availability check ignores the season's own row). The aggregate emits only what the change calls for — `SeasonRenamed` when the name differs, `SeasonActivated` when activation is requested and the season is inactive, both in one append, or no events at all — so rename and activation are atomic, unlike the multi-aggregate profile and player forms. `SeasonRenamed` carries no `changed_by`: seasons have no owner, and `SeasonActivated` records no actor either. The form validates live (`Seasons.change_season/2`). The mix task `mix fskick.seasons.activate` remains for activating by name.

**Games overview:** `/games` (`FskickWeb.GamesLive`, public, in the `:current_user` live_session, "Games" in the nav) lists one season's games newest first as read-only cards: date (`dd.mm.yyyy`, no time), "Team A" / "Team B" rosters sorted by name with links to the player pages, the winner marked with 🏆 and a green tint, the loser dimmed, a draw labelled "Draw", and an empty team shown as "—". The season dropdown and `?season=<id>` preselection mirror the Seasons page. A season without games shows only the dropdown (no count, no message). Data comes from `Fskick.Games.list_season_games/1`, which returns `%Game{}` structs with `player_results: :player` preloaded (sorted by name) at read time — no dedicated projector — so players added later via `PlayerAddedToGame` appear in the rosters; `Games.team_players/2` splits one team out. The `Game.has_many :player_results` / `PlayerResult.belongs_to :player` associations are Ecto metadata only: projected tables deliberately carry **no database foreign keys**, because projectors are independent subscriptions with no ordering guarantee between them, and a foreign-key violation would halt a projector on a valid event.

**Game creation:** `/games/new` (`FskickWeb.GameNewLive`, in the `:manage` live_session) is reached from a "New game" button next to the season dropdown on `/games`, shown to logged-in users only, and carries `?season=<id>`. The form shows the season dropdown again (preselected from the query, falling back to the active season; inactive seasons are allowed), a date (default today, no future dates), the two teams and the outcome. Teams are filled by search-and-add with one `FskickWeb.Components.PlayerPicker` per team (a LiveComponent, see below); the other team's players are passed as `exclude`, and each picker reports its ids to the LiveView (`{PlayerPicker, id, ids}`), which keeps them in `@ids` and merges them into the params on every validation, never as inputs. The outcome is three visually hidden radios styled as toggles ("🏆 Team A won", "Draw 🤝", "🏆 Team B won"), with no default; the panels preview the overview's winner tint and loser dimming. Team and outcome errors show only after a submit. It calls `Fskick.Games.record_game/3`, backed by `Fskick.Games.GameForm`, which adds the web-only rules (both teams need a player, no future date, season and players must exist) and merges `CreateGame`'s own errors onto the form. `mix fskick.games.new` goes through the same path: `Games.create_game/2` only resolves player and season names (and the active-season default) to ids, then shares `GameForm` and the dispatch with `record_game/3`, so every new game follows the same rules. The one-sided games `CreateGame` still accepts exist only in legacy data, recorded by `Fskick.LegacyMigration` dispatching the command directly; tests create them with `one_sided_game_fixture/1`. A game dated today stores the current time, an earlier date 12:00 UTC. `GameCreated.created_by` records the entering user (audit only, not projected); it is `nil` for the mix task, the legacy migration and events stored before it existed. The shared dispatch awaits the game row and every roster row. **Standings and game counts are derived at read time** from `player_results` (per-player `games`/`wins`, a draw is `won: true` for both teams) and `games` (`COUNT`); there are no `player_stats` or `game_counts` tables, so a future change of outcome or teams only has to update `player_results` rows. Double submits are only guarded by `phx-disable-with`.

**Game editing:** `/games/:id/edit` (`FskickWeb.GameEditLive`, in the `:manage` live_session, reached from a pencil link on each card of `/games`, logged-in users only) changes a game's date, outcome and rosters; the season is shown but fixed, and any logged-in user may edit any game. The form shares its team panels, draw toggle and outcome error with the creation form through `FskickWeb.Components.GameFields`, and each `PlayerPicker` starts with the game's current players (its `players` assign). `Fskick.Games.update_game/4` builds one `ChangeGame` command through `GameForm.change_command/4` (same web rules as creation, and a date left unchanged keeps the stored time), returns `{:ok, :unchanged}` without dispatching when nothing differs, and awaits the game row, every roster row of the new rosters and the absence of removed players. `ChangeGame` carries the complete target rosters; the aggregate diffs them against its state (`ChangeGame` shares the roster rules of `Fskick.Games.RosterRules` with `CreateGame`) and emits only what changed: `GameOutcomeChanged`, `GameRescheduled`, `PlayerRemovedFromGame` (names the team) and the existing `PlayerAddedToGame`, stamped with the *target* outcome and `played_at`; a player moved to the other team is a removal plus an addition. The new events are plain facts without rosters or old values, and **their handlers must give the same rows in any order**: `PlayerResults` updates `won`/`played_at` by `game_id` (and team), deletes a removal only for the named team, and upserts on `PlayerAddedToGame`. `changed_by` is audit only. Standings need no handler because they are derived from `player_results`. After a rebuild from the store the aggregate state holds `played_at` as an ISO string, so it compares instants after coercing.

**Game deletion:** the edit page also has a "Delete game" button (any logged-in user) that reveals an inline confirmation (the shared `FskickWeb.Components.DeleteConfirm` function component, which only renders; the LiveView keeps `@confirm_delete` and the `ask_delete`/`cancel_delete`/`delete` handlers; ids `confirm-delete`, `confirm-delete-button`, `cancel-delete`); confirming calls `Fskick.Games.delete_game/2`, which dispatches `DeleteGame` → `GameDeleted` (audit-only `deleted_by`), awaits the absence of the game row and every roster row, and redirects to `/games?season=<id>`. The aggregate resets its state to an empty `%Game{}` on `GameDeleted`, so later commands get `{:error, :not_found}`. `Projectors.Game` deletes the `games` row and `Projectors.PlayerResults` all of the game's `player_results` rows (both keep their `name:`, no replay), so standings, streaks, counts and the trophy hall drop the game automatically.

**Player picker:** `FskickWeb.Components.PlayerPicker` (`lib/fskick_web/components/player_picker.ex`, a LiveComponent) is the shared search-and-add input for choosing players, used by the game and Schnipo forms. It owns the search (case-insensitive substring via `Players.search_players/2`, Enter adds the top match, chosen players excluded), the suggestion list and the chips (streams with DOM ids prefixed by the component id), and sends its parent `{PlayerPicker, id, ids}` whenever the selection changes. The search box has no `name` and sits inside the parent's form, so its colocated `.PlayerPicker` hook does the typing (`search` after `debounce` ms without typing, default 400, stopping the `input` event so the form's `phx-change` never sees it) and Enter (`add_top`, default prevented so the form is not submitted) and clears and refocuses the box after an add; a form of its own would nest inside the parent's. Tests drive it with `render_hook/3` on `#<id>-query` (`"search"`, `"add_top"`) and click the buttons in `#<id>-suggestions`.

**Schnipo:** the yearly Christmas tournament, deliberately separate from games — nothing in `Fskick.Schnipo` touches `player_results`, standings or streaks. `/schnipo` (`FskickWeb.SchnipoLive`, public, "Schnipo" in the nav after Streaks) lists one card per year, newest first, showing only the year and the winners (links to the player pages); logged-in users also see an "Add" button to `/schnipo/new` (`FskickWeb.SchnipoNewLive`, in the `:manage` live_session), which has a date (default today, no future dates) and a `PlayerPicker` (id `winners`) in a single winners panel. `Schnipo.record_winners/3` dispatches `RecordWinners` → `WinnersRecorded` (full date, player ids, audit-only `created_by`). The aggregate (`Fskick.Schnipo.Aggregates.Winners`) is identified by the **year** (`schnipo-<year>`), so the event store itself guarantees one entry per year; the command additionally checks the read model so the form shows "year already has a winner entry", and `record_winners/3` maps the aggregate's `:already_created` to the same error for a lagging projection. The projector (`schnipo_winners`, primary key `year`, plus one `schnipo_winner_players` row per winner, written in the same `Multi`) has no database foreign keys; `Winners.many_to_many :players` (join schema `WinnerPlayer`) is Ecto metadata only, and `Schnipo.list_winners/0` preloads the players sorted by name. There is no mix task. Tests cannot reuse a year (the in-memory event store outlives the sandbox): use `Fskick.SchnipoFixtures.unique_year/0` (a dedicated counter in steps of four, so `year + 1` is free too).

**Schnipo editing:** `/schnipo/:year/edit` (`FskickWeb.SchnipoEditLive`, in the `:manage` live_session, reached from a pencil link on each card of `/schnipo`, logged-in users only) changes an entry's date and winners; any logged-in user may edit. The **year is fixed** — it identifies the aggregate (`schnipo-<year>`) — so the date must stay in the entry's year (and not be in the future). `Fskick.Schnipo.update_winners/4` builds one `ChangeSchnipoEntry` command through `WinnersForm.change_command/4` (named for the entry because it may change only the date; `new/3` takes the read-model entry, so `year` is never cast), returns `{:ok, :unchanged}` without dispatching when nothing differs, and awaits the date, every winner row and the absence of removed ones. The command carries the complete target winners (rules shared with `RecordWinners` in `Fskick.Schnipo.WinnerRules`); the aggregate diffs them against its state (`won_on` after a rebuild is an ISO string, coerced) and emits only what changed: `WinnersRescheduled`, `WinnerRemoved` and `WinnerAdded`, all plain facts with audit-only `changed_by`. **The projector handles them independently of order** (update by `year`, delete by `year`+`player_id`, insert with `on_conflict: :nothing`); it keeps its `name:`, so no replay is needed.

**Schnipo deletion:** the edit page has a "Delete Schnipo entry" button with the same inline confirmation as game deletion. `Fskick.Schnipo.delete_entry/2` dispatches `DeleteSchnipoEntry` → `SchnipoEntryDeleted` (audit-only `deleted_by`) and awaits the absence of the year row and all its winner rows; the projector deletes both in one `Multi`. The aggregate resets to an empty `%Winners{}`, so the year can be recorded again afterwards.

**Trophy hall:** the player details page lists a "Trophy Hall" (hidden when empty) with the player's Schnipo years (`Schnipo.list_player_wins/1`, from `schnipo_winner_players`) and the seasons they finished first in (`Players.list_season_titles/1`). Both are derived at read time, no events or tables. "First" is position 1 of `list_player_stats/1` for the season, so tied players all win; the active season and seasons without games are excluded, and with no active season every season counts.

**Session concept:** authentication is deliberately split across both sides. The *fact* of a login or logout is event-sourced onto the existing user stream — `LogInUser`/`LogOutUser` commands produce `UserLoggedIn`/`UserLoggedOut` events carrying only `user_id`, `session_id` and (for logins) `expires_at`. There is **no Session aggregate**: such an aggregate would enforce no invariant, and a stream per login is not worth the cost. These events are audit history only, so `Fskick.Users.Aggregates.User.apply/2` returns the state unchanged for both — the aggregate's *state* never grows with sessions, only its stream does. There is no projection for them yet.

The *credential* is **not** event-sourced. Session tokens live in a plain `user_sessions` table (`Fskick.Users.Session`, `Fskick.Repo`), written synchronously by request-handling code — never by a projector. That is deliberate on four counts: tokens must be deletable and the event store cannot forget; login stays a single insert instead of a dispatch-and-wait round trip; a read-model rebuild cannot resurrect ended sessions; and the `users` foreign key can keep its `on_delete: :delete_all` cascade for erasure, which would be unsafe if a projector wrote the table (projectors are independent subscriptions and could insert a session before the user row exists). Only the SHA-256 hash of the token is stored; the raw token goes in the signed session cookie.

**Session expiry** is **absolute, one day**, fixed at login by `Fskick.Users.Session.expires_at/1` and never extended — there is no sliding-window renewal. There is deliberately **no `SessionExpired` event**: expiry is a deterministic consequence of the `expires_at` already recorded, not a new fact. It is enforced in two places — `get_user_by_session_token/1` filters on `expires_at`, and `start_session/1` prunes lapsed rows on each login (no sweeper process). `FskickWeb.UserAuth.log_in_user/3` also stores a `live_socket_id` so `log_out_user/1` can broadcast a `"disconnect"` and tear down open LiveViews; note a LiveView mounted before `expires_at` still survives until it reconnects.

**Profile editing:** `/users/profile/edit` (`FskickWeb.UserProfileEditLive`) changes email, player name and password through `Fskick.Users.update_profile/2`. The form spans two aggregates, so there are three self-service events: `UserEmailChanged` and `UserPasswordChanged` on the user stream, `PlayerRenamed` on the player stream (edits of *another* player's data use different events, see player editing below). Every user belongs to exactly one player (`belongs_to :player` on the `Fskick.Users.User` read model; a player need not have a user), and the `Users` context returns users with the player preloaded. `Fskick.Users.ProfileForm` takes only the user and decides which commands a submission calls for and merges their errors onto one changeset; the rules stay on the commands. Email and name produce a command only if they differ from the current value after normalisation. The password is skipped only when all three password fields are empty — any filled field makes all three required. Everything is validated before anything is dispatched, then all commands are dispatched before any projection is awaited, so a slow projector cannot hold back the remaining changes. The dispatches are still not atomic: on any failure the LiveView reloads the saved values into the form and asks the user to check and save again, which is safe because `update_profile/2` diffs against the stored user and applied changes no longer count as changes. The form validates on submit only (no `phx-change`), since checking the current password runs the hasher. A password change leaves existing sessions alone. `UserEmailChanged.email` is PII, so `Fskick.Users.Projectors.User` must keep routing it through `projected_email/1`: on replay every erased user's email decrypts to the same tombstone, which would otherwise collide on the `users.email` unique index.

**Player editing:** `/players/:id/edit` (`FskickWeb.PlayerEditLive`, in the `:manage` live_session, reached from an Edit button on the player details page) lets any logged-in user change a player's name and, when the player has a user, that user's email, through `Fskick.Players.update_player/3`. The details page shows that email and the Edit button to logged-in users only — anonymous visitors never see the email. The changes produce `ChangePlayer` → `PlayerChanged` on the player stream and `ChangeUser` → `UserChanged` on the user stream. Both carry `changed_by` (the acting user's id) and are kept apart from the self-service `PlayerRenamed` / `UserEmailChanged` for the audit trail. `UserChanged.email` is PII under the *changed* user's key and must go through `projected_email/1` like `UserEmailChanged`. `Fskick.Players.PlayerForm` mirrors `ProfileForm`: it diffs against the stored values after normalisation, ignores the email entirely when the player has no user, raises on errors for fields outside the form (they are server-set, so such an error is a bug), and validates live (`phx-change`, nothing to hash). The same dispatch-all-then-await-all, non-atomic, safe-to-retry flow as profile editing applies. Because another user's edit can race an erasure, the `User` aggregate tracks `erased` (set by `UserDataDeleted` — its one state change that is not audit-only) and rejects `ChangeUser` with `{:error, :not_found}` once set; without that, the serializer would raise on the missing crypto key. **Known risk, accepted until roles exist:** any logged-in user can change another user's login email and then request a password reset for it, i.e. take over the account.

**Password reset:** `/users/reset-password` (`FskickWeb.UserForgotPasswordLive`, linked from the log-in page) calls `Fskick.Users.request_password_reset/2`; the emailed link opens `/users/reset-password/:token` (`FskickWeb.UserResetPasswordLive`), which calls `reset_password/2`. Both routes sit in `:redirect_if_authenticated`, and a reset does **not** log the user in or touch existing sessions. Tokens follow the `Session` pattern for the same reasons: a plain `user_password_reset_tokens` table (`Fskick.Users.PasswordResetToken`) written synchronously, only the SHA-256 hash stored, the raw token only in the link (URL-safe Base64). They are valid for 10 minutes and single-use — consumed by one `delete_all`, so "used" and "unknown" are indistinguishable and only one concurrent submit wins. A new request deletes the user's earlier tokens and prunes lapsed ones; a second request within 60 seconds sends nothing. Every well-formed email gets the same response, and the email is sent from a `Fskick.TaskSupervisor` child so timing does not reveal whether an account exists; only blank or malformed emails get an error. The password goes through `ResetUserPassword` → `UserPasswordReset` (kept apart from `UserPasswordChanged` for the audit trail); the request itself is not an event. The input is validated before the token is consumed, so a typo keeps the link usable. Emails live in `Fskick.Users.UserNotifier` (plain text, sender from the `:from` key of the `Fskick.Mailer` config).

**Production email:** `config/runtime.exs` configures `Swoosh.Adapters.Mailtrap` (Mailtrap's HTTPS API; the droplet blocks outbound SMTP ports) from two provider-neutral env vars, `MAIL_API_KEY` and `MAIL_FROM` (the sender, on a domain verified with the provider) — switching provider changes only the adapter line. A prod release refuses to boot without either — that includes `bin/migrate`, so `docker-compose.prod.yml` passes both to the `migrate` and `app` services, and the Helm deployment's `fskick-secrets` Secret would need both keys as well (the chart itself does not list them).

**HTTP stack:** Bandit (not Cowboy)

**Asset pipeline:** esbuild (JS) + Tailwind v4 (CSS), both run as watchers in dev. Only `app.js` and `app.css` bundles are supported — all vendor deps must be imported into those files, never via external `<script src>` or `<link href>` tags.

**CSS:** Tailwind v4 with this exact import block in `assets/css/app.css`:
```css
@import "tailwindcss" source(none);
@source "../css";
@source "../js";
@source "../../lib/fskick_web";
```
Never use `@apply`. Never use a `tailwind.config.js`.

**Email:** Swoosh with Local adapter in dev (preview at `/dev/mailbox`). Use `Req` for HTTP requests — never `:httpoison`, `:tesla`, or `:httpc`.

## Phoenix 1.8 / LiveView rules

- All LiveView templates must begin with `<Layouts.app flash={@flash} ...>` wrapping all content
- Routes that need `current_scope` must be inside the correct `live_session` block; never fix missing-assign errors by adding assigns ad-hoc
- Icons: always `<.icon name="hero-x-mark" />`, never `Heroicons` modules
- Forms: always `to_form/2` → `<.form for={@form}>` → `<.input field={@form[:field]}>`. Never pass a raw changeset to a template
- Collections in LiveViews: always use streams (`stream/3`, `stream_insert/3`, `stream_delete/3`); never assign plain lists for rendered collections
- Links/navigation: `<.link navigate={href}>` / `<.link patch={href}>`, `push_navigate`, `push_patch`. Never `live_redirect` or `live_patch`
- HEEx interpolation: `{...}` in tag attributes and simple values; `<%= ... %>` for block constructs (`if`, `case`, `for`) in tag bodies
- HEEx comments: `<%!-- comment --%>`
- Colocated JS hooks: use `<script :type={Phoenix.LiveView.ColocatedHook} name=".HookName">` (name must start with `.`); never `<script>` tags in templates
- `<.flash_group>` only inside `layouts.ex` — forbidden everywhere else

## Elixir pitfalls to avoid

- Lists have no index access syntax — use `Enum.at/2` or pattern matching
- Rebind `if`/`case`/`cond` results outside the block, not inside
- Never nest multiple modules in one file
- Never use map access syntax (`struct[:field]`) on plain structs — use `struct.field` or `Ecto.Changeset.get_field/2`
- Never use `String.to_atom/1` on user input
- Predicate functions end in `?`, not `is_` prefix
- Fields set programmatically (e.g. `user_id`) must not appear in `cast/3` calls

## Testing

- Test helpers: `ConnCase` (`test/support/conn_case.ex`), `DataCase` (`test/support/data_case.ex`)
- LiveView tests: `Phoenix.LiveViewTest` + `LazyHTML` for assertions
- Always use `start_supervised!/1` for process lifecycle in tests
- Avoid `Process.sleep/1`; use `Process.monitor/1` + `assert_receive {:DOWN, ...}` to wait for process exit
- Use `:sys.get_state/1` to synchronize before next call
- Assert on element presence/structure (`has_element?`, `element/2`), not raw HTML strings
