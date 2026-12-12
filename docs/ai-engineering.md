# AI-assisted development

How TimeTrack was built with Claude Code, who reviewed what, and what the reviews and checks found.
The full bug log, with commits, is [ai-log.md](ai-log.md).

## Models and roles

- **Claude Code with Claude Opus 5.5** wrote most of the implementation, working from
  [PLAN.md](../PLAN.md), the per-step specs in [specs/](specs/) and [CLAUDE.md](../CLAUDE.md),
  normally one commit per step.
- **Claude Sonnet 5.5** ran some sessions (for example the seed script in step 7). `ai-log.md`
  names the model per entry where it was recorded.
- **Claude Sonnet 5.5 via `/code-review`** reviewed the code in
  [step 8](specs/08-ai-review.md). A different model reviews so that it does not share the blind
  spots of the model that wrote the code.
- **A separate review session with Claude Opus 5.5** after step 9 found four more issues, fixed in
  [step 10](specs/10-review-fixes.md). It was the same model that wrote most of the code, not an
  outside party; `ai-log.md` and the step 10 commit message call it the "external code review". Step 8's review had seen the `Location` problem and marked it "won't fix,
  harmless, no client follows them"; it did not flag the concurrent-stop race.

The repository defines no subagents: there was no dedicated implementer or reviewer agent, and
the engineer prompted each step and each check directly.

## Workflow

1. **Design first.** PLAN.md fixed the stack, data model, API, test scenarios and a list of
   AI-generated bugs to watch for (§10) before any code was written.
2. **One spec per step.** Each file in [specs/](specs/) lists the files, the behavior and the
   acceptance criteria. CLAUDE.md requires reading the spec first, checking every criterion
   before committing, and updating the spec in the same commit when it turns out wrong. In
   practice most steps were one commit; steps 7–9 had follow-up commits, and steps 10–11 were
   merged as one pull request. A few manual checks could not be run where the work was done;
   those criteria are marked "not run" in the spec, with the reason.
3. **Project rules in CLAUDE.md.** Time, secrets, backend and frontend rules (for example "never
   use `DateTime.Now`", "keep both the service check and the 23505 → 409 mapping") that every
   session reads.
4. **Checks.** The backend steps ran their tests against real PostgreSQL; step 6 brought up the full Compose
   stack; step 9 followed the README literally from a clean clone on Windows and in Linux,
   including a browser walk-through of the seeded app.
5. **Review.** A `/code-review` pass by a different model (step 8), then the separate review
   (step 10). Every finding got a decision: fix, won't fix or false positive.
6. **Regression tests.** Bugs in code that tests can reach got a failing test first, then the
   fix. Every bug, including those in the seed script, tooling and layout, got an entry in
   `ai-log.md`.
7. **CI.** Since step 11, GitHub Actions runs the tests and builds both images on every push to
   `master` and every pull request.

## Example prompts

Verbatim from the session history. The prompt that produced PLAN.md was in an earlier session that
is not in the saved history, so it is not included.

1. Implement a step: `continue with @docs/specs/03-services.md`
2. Review step: `start with @docs/specs/08-ai-review.md`
3. Check the work against the spec: `Validate  Acceptance criteria for step 7`
4. Follow up on checks the agent had skipped: `validate skipped checks`
5. Keep the docs in sync: `update the Claude.md according to the changes and amend it to the commit`

## Bugs found and fixed

15 entries in `ai-log.md`: 4 found by `/code-review`, 3 by the separate review (Opus 5.5), 6 by manual and
clean-clone checks of the running app, 2 by build or tool failures. Some rows group several related
findings, one row per log entry.

| Bug | Found by | Fix |
|-----|----------|-----|
| Exception handler returned a bodyless 500 when `Accept` excluded JSON | `/code-review`, then a failing test | Write `application/problem+json` directly |
| Timer start validated the description before checking the employee (422 instead of 404) | `/code-review`, then a failing test | Existence check first |
| Employee row subscription without `takeUntilDestroyed` | `/code-review`, then a failing test | `takeUntilDestroyed(this.destroyRef)` |
| UTC conversion outside `time.ts`, stale list handling | `/code-review` | `toUtcIso` in `time.ts`, reload after add, latest-wins load |
| Running entries were listed for future periods (next week showed 2 rows with 0 s, not the empty state) | manual clean-clone check | A running entry ends at now for the overlap test |
| Seed script numbered weekdays before `LIMIT`, so one entry was never inserted | manual check | Number the days in an outer query |
| Wrong step 2 spec/tooling assumptions (KeyPerFile package, `global.json`) | build and test failures | Spec corrected |
| Dev container created `frontend/` and `node_modules` root-owned | `npm install` failure | `chown` in `postCreateCommand` |
| Swagger UI returned 404 in the dev container (no Development environment) | clean-clone check | `ASPNETCORE_ENVIRONMENT` in `containerEnv` |
| One failed step left the dev container half set up | manual check after a rebuild | `post-create.sh` with retries and independent steps |
| `Location` headers pointed to paths without a GET | separate review (Opus 5.5) | `GET /api/employees/{id}` and `GET /api/employees/{id}/timer` |
| Two concurrent stops both succeeded; the second overwrote the stop time | separate review (Opus 5.5) | Conditional `UPDATE … WHERE stopped_at IS NULL`, 409 for the loser |
| Report period unbounded, rows sorted in memory; report page could show an older response over a newer one | separate review (Opus 5.5) | 366-day limit (422), `ORDER BY` in SQL, latest-wins request in `ReportPage.show()` |
| Employee names wrapped after widening the task input | manual check while taking the screenshot | `white-space: nowrap` on the name cell |
| README screenshots used a monospace fallback font | manual check of the images | Inter installed for the capture (step 13) |

## What the log shows

- **Tests written by the same model share its assumptions.** The concurrent-stop bug and the
  unresolvable `Location` headers both had tests; the tests checked what the code did (one stop,
  the header value) rather than what could go wrong (two stops at once, following the header).
- **A review verdict is a judgment, not a fact.** Step 8 dismissed the dangling `Location`
  headers as harmless because no client followed them; the next review counted them as a bug,
  and the fix was two small GET endpoints.
- **Running the app finds what tests miss.** The future-period bug was invisible in unit tests
  because the duration was correctly clipped to 0; only the report screen showed rows where the
  empty state belonged.
- **Rules written down get checked.** Two of the `/code-review` findings were violations of
  CLAUDE.md rules (`DestroyRef`, UTC conversion only in `time.ts`), which gave the reviewer
  something concrete to check against.
- **Specs can be wrong too.** Step 2's spec assumed a package and omitted tooling; the spec was
  corrected in the same commit, as CLAUDE.md requires.
