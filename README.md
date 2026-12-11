# TimeTrack

[![CI](https://github.com/victor-v-shevchenko/TimeTrack/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/victor-v-shevchenko/TimeTrack/actions/workflows/ci.yml?query=branch%3Amaster)

**A small time-tracking app that handles concurrent timer operations, time zones and report
boundaries, with tests against a real database for each.**
ASP.NET Core (.NET 10) Minimal API, EF Core with Npgsql, PostgreSQL 17, Angular, Docker Compose.

![Employees page with a running timer](docs/screenshot.png)

## Overview

A team needs to know who worked on what and for how long. TimeTrack lets you add employees,
start and stop a timer with a task description for each of them, and see the entries and the
total time per employee for any period. Data lives in PostgreSQL and survives restarts.

![Report for Alice Example: entries and total for the week](docs/report-screenshot.png)

The feature list is short on purpose. The work is in what can go wrong around it: two clicks on
Stop at the same moment, an entry that crosses midnight or the end of a report period, a timer
that is still running, a browser in a different time zone from the server.

It is an independent portfolio project that started from a take-home exercise, built step by
step with Claude Code under written specs ([how](#ai-development-workflow)). Authentication is
out of scope, and all data is fictional ([scope](#scope-and-limitations)).

## Engineering highlights

### Database concurrency

| Problem | Approach | Benefit | Details |
| --- | --- | --- | --- |
| An employee must never have two running timers, but two Start requests can arrive together | A service check, plus the partial unique index `ux_time_entries_one_running` on `(employee_id) WHERE stopped_at IS NULL`; a unique violation (23505) on that index is mapped to 409 | The database guarantees the rule; of ten parallel starts, exactly one gets 201 and nine get 409 | [PLAN.md §3](PLAN.md#3-data-model), `TimerTests.Parallel_starts_give_one_201_and_nine_409` |
| Two Stop requests that read the same running entry would both save, and the second would overwrite the stop time | Stop closes the entry with one conditional `UPDATE … WHERE id = @id AND stopped_at IS NULL` (`ExecuteUpdateAsync`); 0 rows updated → 409 | The first stop time is final; of ten parallel stops, exactly one gets 200 | [AI log](docs/ai-log.md#concurrent-stops-both-succeeded), `TimerTests.Parallel_stops_give_one_200_and_nine_409` |

A check in the service alone is not enough: both requests can run the check before either one
writes, so both pass. The service check gives a clear 409 in the common case; the index and the
conditional update decide the race. CLAUDE.md requires keeping both.

### Time handling

| Problem | Approach | Benefit | Details |
| --- | --- | --- | --- |
| Server and browser can be in different time zones, and days are not always 24 hours long | All times are `DateTimeOffset` in UTC (`timestamptz`); only the UI converts, in one unit-tested file, [`core/time.ts`](frontend/src/app/core/time.ts) | One conversion point, built on calendar-day arithmetic rather than 24-hour steps | [`time.spec.ts`](frontend/src/app/core/time.spec.ts) |
| Entries cross midnight and report boundaries | Report periods are half-open `[from, to)`; an entry is included if it overlaps the period, and its duration is clipped to it. The UI sends `to` as the day after the selected end date at local midnight | Consecutive periods never count the same second twice | [PLAN.md report rules](PLAN.md#report-rules), `ReportServiceTests.Entry_is_clipped_at_period_end` |
| A running entry has no end time | It counts up to the current time, clipped to the period, and is not listed for periods that start after now | Live totals, and an empty future period shows the empty state | `ReportServiceTests.Running_entry_is_not_listed_for_a_period_in_the_future` |
| Tests that depend on the wall clock are slow or flaky | `TimeProvider` is injected everywhere (`DateTime.Now` is banned in CLAUDE.md); tests use `FakeTimeProvider` | "Start, advance 30 minutes, stop" is exactly 1800 s, every run | `TimerTests.Start_advance_stop_gives_one_closed_entry_of_1800_seconds` |

### API correctness

| Problem | Approach | Benefit | Details |
| --- | --- | --- | --- |
| Business rules scattered across HTTP handlers | Minimal API endpoints only map HTTP to services; rules live in `EmployeeService`, `TimerService`, `ReportService` | Rules are tested at service level and over HTTP | [PLAN.md §4](PLAN.md#4-api) |
| Inconsistent error responses | Services throw `AppException` subclasses (404, 409, 422); one `IExceptionHandler` writes RFC 7807 `application/problem+json`, whatever the `Accept` header says | Every error has the same shape; 422 names the invalid field | [API errors](docs/api.md#errors), `TimerTests.Problem_is_returned_when_Accept_excludes_json` |
| Unbounded queries | A report period is limited to 366 days (422 above that); rows are ordered in SQL, durations summed in C# | Bounds the rows one request loads | [API reports](docs/api.md#reports), `ReportTests.Period_longer_than_366_days_is_422` |

### Security and configuration

| Problem | Approach | Benefit | Details |
| --- | --- | --- | --- |
| Credentials in source code, images or `docker inspect` output | Credentials come from a gitignored `.env`; the connection string is a Compose secret mounted at `/run/secrets/ConnectionStrings__Default` and read with `AddKeyPerFile` | Nothing secret in the repo, the image layers or the container environment | [PLAN.md §6](PLAN.md#6-configuration-and-secrets) |
| A missing setting fails late with a confusing error | Compose refuses to start without `.env`; the API stops at startup if the connection string is missing, and never logs it | Misconfiguration fails at once, with a clear message | [Configuration](docs/development.md#configuration-and-secrets), `PersistenceTests.Missing_connection_string_fails_fast` |

Local Compose secrets are plain bind-mounted files, not encrypted. They keep credentials out of
the repo, the images and the environment; a real deployment would use an encrypted secret store
behind the same configuration key.

## Architecture

```mermaid
flowchart LR
    B["Browser"] --> NGINX
    subgraph webC ["web container"]
        NGINX["nginx<br/>Angular build,<br/>proxies /api"]
    end
    subgraph apiC ["api container"]
        EP["Minimal API endpoints<br/>/api/employees, timer,<br/>reports"] --> SVC["Services<br/>business rules"]
        SVC --> EF["EF Core + Npgsql<br/>migrations on startup"]
        SVC -. "AppException" .-> EH["IExceptionHandler<br/>ProblemDetails"]
    end
    subgraph dbC ["db container"]
        PG[("PostgreSQL 17<br/>pgdata volume")]
    end
    NGINX -- "/api/*" --> EP
    EF --> PG
    SEC["Compose secrets<br/>from .env"] -. "connection string" .-> apiC
    SEC -. "password" .-> dbC
```

Three containers from one [docker-compose.yml](docker-compose.yml). nginx serves the Angular
build and proxies `/api`, so the browser talks to one origin and no CORS is needed. The API
applies committed EF Core migrations on startup and waits for a healthy database.

The application has no repositories, mediators or mapping libraries: endpoints call services,
services use the `DbContext`. With three services and two tables, those layers would mostly
forward calls; the rules are enforced in the services and the database instead. The full design
is in [PLAN.md](PLAN.md).

| Layer | Technology |
| --- | --- |
| API | ASP.NET Core Minimal API on .NET 10, RFC 7807 problem details, Swagger UI in Development |
| Data | PostgreSQL 17, EF Core 10 with Npgsql, snake_case naming, committed migrations |
| UI | Angular 22: standalone components, signals, `inject()`, the new control flow |
| Tests | xUnit v3 with `WebApplicationFactory` and `FakeTimeProvider` against real PostgreSQL; Vitest |
| Run | Docker Compose with secrets; a VS Code dev container for development; GitHub Actions CI |

## Quick start

Needs only Docker.

```bash
git clone https://github.com/victor-v-shevchenko/TimeTrack.git && cd TimeTrack
cp .env.example .env    # then set POSTGRES_PASSWORD to any value
docker compose up --build
```

In PowerShell, copy the file with `Copy-Item .env.example .env`.

Open http://localhost:8080. To load fictional demo data, see [seed/README.md](seed/README.md).

Data is kept in the `pgdata` volume:

```bash
docker compose down       # stops the stack, keeps the data
docker compose down -v    # DESTRUCTIVE: also deletes the volume and all data
```

Postgres applies the password only when it creates the volume, so after changing it run
`docker compose down -v` (which deletes the data).

The dev container, running the tests and the configuration details are in
[docs/development.md](docs/development.md).

## Testing and quality

Backend tests are xUnit against a real PostgreSQL, with no mocks of `DbContext`. `ApiFactory`
creates one database per test class from the same connection string the app uses, applies the
migrations and drops it afterwards, so test classes never share state. Time is a
`FakeTimeProvider`. The timer, report and employee rules are tested both at service level and
over HTTP.

- **Concurrency:** ten parallel starts and ten parallel stops on one employee, over HTTP and
  against the services; the partial index itself is tested against the database.
- **Report boundaries:** clipping at both ends, entries that only touch a boundary, running
  entries, future periods, empty periods, non-UTC offsets, `from >= to` and the 366-day limit.
- **Persistence:** data written by one app instance, including a running timer, is read by a new
  instance on the same database; a missing connection string fails at startup.
- **API contract:** validation and duplicate names, 404 before 422, problem details for any
  `Accept` header, `Location` headers that resolve to a GET.
- **Frontend (Vitest):** `ApiService`, UTC date conversion across month and year boundaries,
  error messages, the report empty state, the start/stop row, and stale responses. The
  conversion test around 2026-03-29 exercises a DST change only when run in a time zone that
  has one; CI runs in UTC, where it passes without testing DST.
- **CI** ([workflow](.github/workflows/ci.yml)): on every push to `master` and every pull request,
  the backend tests run against a PostgreSQL 17 service container, the frontend tests and
  production build run, and both Docker images are built.

The CI run on `master` on 2026-11-17 (`3c6ad0f`, the most recent one when this was written)
passed 67 backend and 34 frontend tests. Both projects build with nullable reference types and
warnings as errors. Coverage is not measured and there is no linter or static-analysis gate
beyond the compiler; the scope was kept small.

Some regression tests for bugs that were found and fixed:

| Test | Guards against |
| --- | --- |
| `TimerTests.Parallel_stops_give_one_200_and_nine_409` | Concurrent stops both succeeding and overwriting the stop time |
| `ReportServiceTests.Running_entry_is_not_listed_for_a_period_in_the_future` | Running entries showing up as 0 s rows in next week's report |
| `report.page.spec.ts`: "keeps the latest report when an older response arrives after it" | A slow, older response replacing a newer report |
| `TimerTests.Problem_is_returned_when_Accept_excludes_json` | Errors escaping as a bodyless 500 |

The core scenarios are covered by `TimerTests.Restart_creates_second_entry_and_leaves_the_first_unchanged`
(restart the timer), `ReportTests.Empty_report_lists_every_employee_with_zero` and
`Empty_report_filtered_by_employee_without_entries_has_one_zero_total` (empty report), and
`PersistenceTests.Data_survives_restart` (persistence).

## AI development workflow

Claude Code wrote most of the implementation, with Claude Opus 5.5 and in some sessions
Sonnet 5.5 (the AI log names the model where it was recorded). The engineer drove the work step by step, prompting each step and each check
directly ([example prompts](docs/ai-engineering.md#example-prompts)).

- **Design and specs first:** [PLAN.md](PLAN.md) fixed the design and listed the AI-generated
  bugs to watch for; [docs/specs/](docs/specs/) has one spec per step with acceptance criteria,
  normally one commit per step. Steps 7–9 took follow-up commits, and steps 10–11 were merged
  in one pull request. Criteria that were not run are marked as such in the spec, with the
  reason.
- **Project rules:** [CLAUDE.md](CLAUDE.md) holds the rules every session reads, such as "inject
  `TimeProvider`", "keep both the service check and the 23505 → 409 mapping", "date ↔ UTC
  conversion only in `core/time.ts`".
- **Review:** Claude Sonnet 5.5 reviewed the code with `/code-review` (step 8), a different model
  from the one that wrote most of it. A later separate review session with Claude Opus 5.5, the
  same model that wrote most of the code, found four more issues (step 10), including one that step 8 had
  marked "won't fix, harmless".
- **Checks:** tests against real PostgreSQL, a clean-clone run that followed the README
  literally, browser checks of the seeded app, and CI.
- **Regression tests and a log:** bugs in code that tests can reach got a failing test before
  the fix; every bug, including seed, tooling and layout ones, got an entry in the
  [AI log](docs/ai-log.md): 13 so far.

Three examples:

- **Concurrent stops overwrote the stop time.** Stop loaded the entry and saved it through change
  tracking, so two stops both returned 200. Start was protected by the index; stop had no
  equivalent. Found by the separate review (Opus 5.5); fixed with a conditional update. *Lesson:* protect
  every write path that a race can reach, not only the one the plan names; the tests had checked
  one stop, not two at once.
- **Running entries appeared in future periods.** The overlap filter treated a running entry as
  open-ended, so next week's report listed it with 0 s instead of the empty state. The duration
  was right, so no unit test noticed. Found in the clean-clone check of the seeded stack.
  *Lesson:* "running" means "ends now", not "ends never"; running the real app found what tests
  missed.
- **Stale responses replaced newer ones.** The employee list and, later, the report page could
  apply an older HTTP response after a newer one. Found by `/code-review` and the separate review (Opus 5.5);
  fixed with latest-wins requests and tests that deliver responses out of order. *Lesson:* a
  pattern fixed in one component has to be checked in every similar one.

Roles, the workflow, example prompts and the full table of bugs: [docs/ai-engineering.md](docs/ai-engineering.md).

## Documentation

| Document | What's in it |
| --- | --- |
| [PLAN.md](PLAN.md) | The design: stack, data model, API, report rules, configuration and secrets, Compose, dev container, tests |
| [docs/specs/](docs/specs/) | One spec per implementation step, with acceptance criteria |
| [CLAUDE.md](CLAUDE.md) | Project rules for Claude Code, and the [command reference](CLAUDE.md#commands) |
| [docs/api.md](docs/api.md) | Endpoints, status codes, report rules, a `curl` example |
| [docs/development.md](docs/development.md) | Dev container, dev loop, tests, configuration and secrets |
| [docs/ai-engineering.md](docs/ai-engineering.md) | Models and roles, workflow, example prompts, bug summary |
| [docs/ai-log.md](docs/ai-log.md) | Every AI-generated bug found, how it was found and fixed |
| [seed/README.md](seed/README.md) | Loading the fictional demo data |

## Scope and limitations

**Implemented:** employees (create, list), one running timer per employee (start, stop, restart),
reports per employee and period with totals, persistence in PostgreSQL, the tests and CI
described above.

**Not implemented:** authentication (out of scope by design), editing or deleting entries or
employees, CSV export, pagination, per-user time zone settings.

**Known limitations:**
- **No authentication:** anyone who can reach the app can read and change all data
- **Migrations run at every startup** (`Database.Migrate()`), in every environment, so the API's
  database user needs rights to change the schema. EF Core takes a lock so two instances don't
  migrate at once, but there is no separate, reviewed migration step
- **Plain HTTP:** nginx listens on port 80 inside the container, with no TLS
- **Port 8080 is published on all interfaces** (`"8080:80"`), so the app is reachable from the
  local network, not only from the machine running it
- **Compose secrets are plain files**, not encrypted (see [Security and configuration](#security-and-configuration))
- **DST is not tested in CI:** see [Testing and quality](#testing-and-quality)

It is a demo and portfolio project, not production-hardened.

### Possible improvements

- **Authentication and roles,** so each employee sees and changes only their own entries
- **Editing and deleting entries,** to correct a forgotten Stop
- **CSV export,** to take a report into payroll or a spreadsheet
- **Pagination** of the employee list and the report entries, which are now loaded in full
  (a report is bounded only by the 366-day limit)
- **Per-user time zone settings,** instead of the browser's own time zone
- **An external, encrypted secret store** behind the same configuration key
- **A separate migration step** at deployment, with a schema-owner user apart from the app's
- **A pinned time zone for the frontend tests** (for example `TZ=Europe/Berlin`), so CI
  exercises the DST case
- **Splitting the dev container** per frontend and backend

## License

[MIT](LICENSE)
