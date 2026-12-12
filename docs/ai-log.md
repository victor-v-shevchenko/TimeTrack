# AI log

Bugs and wrong output produced by AI tools, how they were found, and how they were fixed.

## Template
### <short title>
- **Step / commit:** <step N, hash>
- **Tool / model:** Claude Code, Opus 5.5 | /code-review, Sonnet 5.5
- **What the AI produced:** <code or behavior>
- **How it was found:** failing test | /code-review | manual check
- **Fix:** <what changed, commit link>

### Report listed running entries for periods in the future
- **Step / commit:** step 3, `667d316`
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** the overlap filter treated a running entry (`stopped_at IS NULL`) as open-ended, so it
  matched any period after its start. A report for next week listed every running entry with 0 s instead of showing
  the empty state, although the duration was correctly clipped to 0.
- **How it was found:** manual check in the clean-clone run of the seeded stack (step 9): next-week report returned 2 entries.
- **Fix:** a running entry ends at `now` for the overlap test (`(StoppedAt ?? now) > from`), with a failing test first,
  `Step 9: README`.

### Seed script numbered weekdays before applying LIMIT
- **Step / commit:** step 7, `Step 7: Seed data`
- **Tool / model:** Claude Code, Sonnet 5.5
- **What the AI produced:** `days` CTE computed `row_number()` over all 15 candidate weekdays in the same
  query as `ORDER BY … LIMIT 10`, so `n = 5` (used for the midnight-crossing entry) did not point at
  one of the 10 selected days and the entry was silently not inserted.
- **How it was found:** manual check — querying for entries with `stopped_at::date <> started_at::date`
  after the first run returned only Alice's running entry.
- **Fix:** select the 10 days in a subquery and number them in the outer query (same commit).

### Exception handler depended on the Accept header
- **Step / commit:** step 4, `d4eac25`
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `AppExceptionHandler` returned the result of `IProblemDetailsService.TryWriteAsync`,
  which is `false` when `Accept` excludes JSON. The exception then escaped as a bodyless 500 instead of the 404/409/422.
- **How it was found:** /code-review, Sonnet 5.5; reproduced with a failing test (`Accept: text/html`).
- **Fix:** write `application/problem+json` directly, `ba8456b`.

### Timer start validated the body before the employee existed
- **Step / commit:** step 3, `667d316`
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `StartAsync` checked the description first, so `POST /employees/9999/timer/start` with a
  blank description returned 422, while `Stop` correctly returned 404.
- **How it was found:** /code-review, Sonnet 5.5; failing test first.
- **Fix:** existence check moved first, `ba8456b`.

### Employee row ignored the DestroyRef rule
- **Step / commit:** step 5, `e07944a`
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `request.subscribe` in `EmployeeRow.run()` had no `takeUntilDestroyed`, although
  CLAUDE.md requires it and the other components do it. A late response updated signals and emitted on a destroyed row.
- **How it was found:** /code-review, Sonnet 5.5; failing test (destroy while request in flight).
- **Fix:** `takeUntilDestroyed(this.destroyRef)`, `5effdad`.

### Minor: UTC conversion outside `core/time.ts`, stale list handling
- **Step / commit:** step 5, `e07944a`
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `toISOString()` called in `ApiService` (CLAUDE.md: only in `time.ts`); a new employee
  appended to the end of the list instead of reloading in server order; overlapping list loads could apply a stale response.
- **How it was found:** /code-review, Sonnet 5.5. Low impact: the output was correct for the common path.
- **Fix:** `toUtcIso` in `time.ts`, reload after add, latest-wins load, `5effdad`.

### Minor: step 2 spec/tooling assumptions were wrong
- **Step / commit:** step 2, `c8eb567`
- **Tool / model:** Claude Code (plan and specs)
- **What the AI produced:** the spec listed a KeyPerFile package (it ships with the shared framework), and omitted
  `global.json` for the Microsoft.Testing.Platform runner and the EF Core Relational pin that avoids a version conflict.
- **How it was found:** build and test failures while implementing.
- **Fix:** spec corrected in the same commit.

### Minor: dev container created `frontend/` and `node_modules` root-owned
- **Step / commit:** step 5, `e07944a`
- **Tool / model:** Claude Code
- **What the AI produced:** a `postCreateCommand` that did not chown the frontend directory and the `node_modules` volume.
- **How it was found:** `npm install` failed with permission errors.
- **Fix:** chown added to `postCreateCommand`, same commit.

### Minor: Swagger UI not available in the dev container
- **Step / commit:** step 4 (Swagger criterion) and step 2 (dev container), fixed in step 9
- **Tool / model:** Claude Code
- **What the AI produced:** a dev container without `ASPNETCORE_ENVIRONMENT`, and no `launchSettings.json`, so
  `dotnet watch` ran as Production and `/swagger` returned 404. The README promised it at :5000/swagger. The step 4
  criterion was only checked by a test that sets the environment explicitly.
- **How it was found:** clean-clone check in a fresh Dev Container.
- **Fix:** `containerEnv` `ASPNETCORE_ENVIRONMENT=Development` in `devcontainer.json`.

### Minor: one failed step left the dev container half set up
- **Step / commit:** step 1 (dev container), extended in step 5 and `3bdff45`
- **Tool / model:** Claude Code, Sonnet 5.5
- **What the AI produced:** a `postCreateCommand` with every step joined by `&&` and the large browser downloads
  before `npm ci`. When it stopped early, `dotnet-ef`, the browsers and the npm packages were all missing.
- **How it was found:** manual check after a rebuild. The original error was not captured and did not reproduce.
- **Fix:** `.devcontainer/post-create.sh` with retries, independent steps, build tools first, a log and a summary.

### `Location` headers pointed to paths without a GET
- **Step / commit:** step 4 (endpoints), fixed in step 10
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `POST /api/employees` returned `Location: /api/employees/{id}` and timer start returned
  `/api/employees/{id}/timer`, but neither path was mapped, so following them gave 404. A test asserted the header
  value without following it.
- **How it was found:** external code review (Claude, Opus 5.5) after step 9.
- **Fix:** `GET /api/employees/{id}` and `GET /api/employees/{id}/timer`, with tests that follow the header, `Step 10: Review fixes`.

### Concurrent stops both succeeded
- **Step / commit:** step 3 (services), fixed in step 10
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `StopAsync` loaded the running entry and saved `stopped_at` through change tracking. Two
  stops that read the same entry both returned 200, and the second overwrote the first stop time. The start path was
  protected by the partial unique index; stop had no equivalent guard.
- **How it was found:** external code review (Claude, Opus 5.5) after step 9.
- **Fix:** one conditional `UPDATE … WHERE id = @id AND stopped_at IS NULL` (`ExecuteUpdateAsync`); 0 rows → 409.
  Parallel-stop tests at HTTP and service level, `Step 10: Review fixes`.

### Minor: unbounded report period, sorting in memory, report responses out of order
- **Step / commit:** steps 3 and 5, fixed in step 10
- **Tool / model:** Claude Code (writing model not recorded)
- **What the AI produced:** `GET /api/reports` accepted any period and sorted rows after loading them all;
  `ReportPage.show()` didn't cancel a previous request, unlike `EmployeesPage.load()`.
- **How it was found:** external code review (Claude, Opus 5.5) after step 9.
- **Fix:** 366-day limit (422), `ORDER BY started_at, id` in SQL, latest-wins request in the report page, `Step 10: Review fixes`.

### Employee names wrapped after widening the task input
- **Step / commit:** `94be8f6` (employees page layout), fixed in the next commit
- **Tool / model:** Claude Code (Opus 5.5)
- **What the AI produced:** the task cell got `width: 100%` so the input would fill it, which squeezed the Employee
  column to its minimum; two-word names like "Alice Example" wrapped onto two lines.
- **How it was found:** manual check while taking the README screenshot against the seeded compose stack.
- **Fix:** `white-space: nowrap` on the name cell.

### README screenshots used a monospace fallback font
- **Step / commit:** steps 10–12 (`3c6ad0f`, `c34cece`), fixed in step 13
- **Tool / model:** Claude Code (Opus 5.5)
- **What the AI produced:** both screenshots were taken in a browser with no sans-serif font installed, so
  `system-ui, …, sans-serif` fell back to Liberation Mono and the app looked unlike it does on a normal desktop.
- **How it was found:** manual check of the README images by the author.
- **Fix:** Inter installed for the capture and checked by comparing text widths, `Step 13: Retake the screenshots`.
